import { setTimeout as sleep } from 'node:timers/promises';

import type { Auth } from 'firebase-admin/auth';
import {
  type DocumentData,
  type DocumentReference,
  type Firestore,
  GrpcStatus,
  Timestamp,
} from 'firebase-admin/firestore';

import { DEMO_STAFF, STORE_ID } from './constants.ts';
import { hasCode } from './errors.ts';
import { addMinutes, slotId } from './jst_time.ts';
import {
  BOOKING_RULES,
  BUSINESS_HOURS,
  MENUS,
  SEED_CREATED_AT,
  STAFF_MEMBER,
  STORE,
  buildSampleReservations,
} from './seed_data.ts';

/** Auth の一括削除（deleteUsers）と一覧（listUsers）の 1 回あたりの上限。 */
const AUTH_BATCH_SIZE = 1000;
/** 一括削除は 1 秒に 1 回までに制限されているので、次の回まで少し余裕を持って待つ。 */
const AUTH_DELETE_INTERVAL_MS = 1100;
/** デモ用スタッフアカウントの作り直しを、作成に失敗したときにやり直す回数の上限。 */
const MAX_STAFF_ACCOUNT_ATTEMPTS = 3;
/** 店舗のデータの入れ直しを、訪問者の書き込みとぶつかったときにやり直す回数の上限。 */
const MAX_STORE_RESET_ATTEMPTS = 3;
/** やり直す前に待つ時間（ミリ秒）。やり直すたびに 1 倍・2 倍と延ばす。 */
const RETRY_DELAY_MS = 1000;
/** 店舗のデータの削除を、何も残っていないことを確かめられるまで繰り返す回数の上限。 */
const MAX_DELETE_PASSES = 5;

export interface ResetResult {
  /** 削除したアカウントの数（デモ用スタッフアカウントを除く）。 */
  readonly deletedAccounts: number;
  /** 入れ直したサンプル予約の数。 */
  readonly sampleReservations: number;
}

/**
 * デモを初期状態に戻す（仕様書の要件 70・71）。何度実行しても同じ状態になる。
 *
 * 途中で失敗してもスタッフがログインできる場合を増やすため、次の順で進める。
 * 1. デモ用スタッフアカウントを作り直す（ほかのアカウントの削除より先に済ませる）。
 *    ここで失敗し続けたときだけは、アカウントがない状態で中止することがある
 *    （{@link recreateDemoStaffAccount}）。
 * 2. ほかのアカウントをすべて削除する。
 * 3. 店舗のデータを入れ直す。
 *
 * @param params.now 現在時刻。サンプル予約を入れる日を決める。
 * @param params.retryDelayMs やり直す前に待つ時間（テストで短くする）。
 */
export async function resetDemoData({
  auth,
  firestore,
  now = new Date(),
  retryDelayMs = RETRY_DELAY_MS,
}: {
  auth: Auth;
  firestore: Firestore;
  now?: Date;
  retryDelayMs?: number;
}): Promise<ResetResult> {
  const emailHolders = await recreateDemoStaffAccount(auth, retryDelayMs);
  const others = await deleteAllAccounts(auth, { except: [DEMO_STAFF.uid] });
  const sampleReservations = await resetStore(firestore, now, retryDelayMs);
  return { deletedAccounts: emailHolders + others, sampleReservations };
}

/**
 * アカウントをすべて削除する（匿名アカウントも含む）。
 *
 * @param options.except 削除しないアカウントの UID。
 * @param options.batchSize 1 回に一覧を取る数と、1 回に削除する数（どちらも上限は 1000）。
 * @returns 削除したアカウントの数。
 */
export async function deleteAllAccounts(
  auth: Auth,
  {
    except = [],
    batchSize = AUTH_BATCH_SIZE,
    intervalMs = AUTH_DELETE_INTERVAL_MS,
  }: { except?: readonly string[]; batchSize?: number; intervalMs?: number } = {},
): Promise<number> {
  const uids: string[] = [];
  let pageToken: string | undefined;
  do {
    const page = await auth.listUsers(batchSize, pageToken);
    uids.push(
      ...page.users
        .map((user) => user.uid)
        .filter((uid) => !except.includes(uid)),
    );
    pageToken = page.pageToken;
  } while (pageToken);

  for (let i = 0; i < uids.length; i += batchSize) {
    if (i > 0) {
      await sleep(intervalMs);
    }
    const result = await auth.deleteUsers(uids.slice(i, i + batchSize));
    if (result.failureCount > 0) {
      const reasons = result.errors
        .map(({ error }) => error.message)
        .join(' / ');
      throw new Error(
        `アカウントを ${result.failureCount} 件削除できませんでした: ${reasons}`,
      );
    }
  }
  return uids.length;
}

/**
 * デモ用スタッフアカウントを、同じ UID で作り直す。
 *
 * 公開された認証情報で変えられるのは、メールアドレス・パスワード・表示名だけではない
 * （写真の URL、ほかのログイン方法の追加など）。項目ごとに戻すと漏れが出るので、
 * 削除して作り直すことで、アカウント全体を決まった状態にする。
 * 作り直すと、それまでのログイン状態は次のトークンの更新（最大 1 時間）で切れる。
 *
 * 初期値のメールアドレスを別のアカウントが使っていたら、そのアカウントを削除する。
 *
 * アカウントを削除したあとで失敗したら（削除と作成の間にメールアドレスを取られた、
 * 一時的な通信のエラーなど）、少し待って削除からやり直す。それでも失敗したときは、
 * アカウントがない状態で終わるので、そのことをエラーで伝える。
 * 最初の削除より前に失敗したとき（接続できないなど）は、何も変えていないので、やり直さない。
 *
 * @returns 削除した、デモ用スタッフ以外のアカウントの数。
 */
async function recreateDemoStaffAccount(
  auth: Auth,
  retryDelayMs: number,
): Promise<number> {
  const { uid, email, password, displayName } = DEMO_STAFF;
  let deletedEmailHolders = 0;
  // デモ用スタッフアカウントがない状態になったか（削除した、または最初からなかった）。
  let isAccountAbsent = false;
  for (let attempt = 1; ; attempt++) {
    try {
      await deleteAccountIfExists(auth, uid);
      isAccountAbsent = true;
      const holder = await ignoringAuthError('auth/user-not-found', () =>
        auth.getUserByEmail(email),
      );
      if (holder && (await deleteAccountIfExists(auth, holder.uid))) {
        deletedEmailHolders += 1;
      }
      await auth.createUser({ uid, email, password, displayName });
      return deletedEmailHolders;
    } catch (error) {
      if (!isAccountAbsent) {
        // まだ何も変えていない（接続できない、認証情報がないなど）。やり直しても直らないので、
        // 元のエラーをそのまま伝える。
        throw error;
      }
      if (attempt === MAX_STAFF_ACCOUNT_ATTEMPTS) {
        const deletedNote =
          deletedEmailHolders > 0
            ? `初期値のメールアドレスを使っていた別のアカウント ${deletedEmailHolders} 件は、削除済みです。それ以外の`
            : 'ほかの';
        throw new Error(
          `デモ用スタッフアカウントの作り直しに ${MAX_STAFF_ACCOUNT_ATTEMPTS} 回続けて失敗したので、中止しました。` +
            '今はデモ用スタッフアカウントがなく、スタッフとしてログインできません。' +
            `${deletedNote}アカウントと店舗のデータには手を付けていません。原因を確かめて、もう一度実行してください。`,
          { cause: error },
        );
      }
      await sleep(retryDelayMs * attempt);
    }
  }
}

/**
 * アカウントを削除する。すでになければ、何もしない。
 *
 * @returns 削除したら true。すでになかったら false。
 */
async function deleteAccountIfExists(auth: Auth, uid: string): Promise<boolean> {
  const deleted = await ignoringAuthError('auth/user-not-found', async () => {
    await auth.deleteUser(uid);
    return true;
  });
  return deleted ?? false;
}

/** `action` を実行する。指定したエラーコードで失敗したときは、エラーにせず undefined を返す。 */
async function ignoringAuthError<T>(
  code: string,
  action: () => Promise<T>,
): Promise<T | undefined> {
  try {
    return await action();
  } catch (error) {
    if (hasCode(error, code)) {
      return undefined;
    }
    throw error;
  }
}

/**
 * 店舗の下のデータを初期状態に戻して、サンプル予約を入れ直す。
 *
 * 初期データが持つドキュメント（店舗・スタッフの役割・営業時間・メニュー・担当者）は、
 * 消さずに上書きする。スタッフの役割と設定がない時間を作らないためである
 * （役割のドキュメントがないと、ログイン中のスタッフの書き込みが拒否される）。
 * それ以外のドキュメント（予約・占有の記録・休業日・追加されたメニューや担当者など）は消す。
 *
 * 削除と入れ直しは 1 回の書き込みにできないので、その間に訪問者（トークンがまだ有効な人）が
 * 書き込むことがある。予約と占有の記録が食い違ったまま残らないよう、次のように進める。
 *
 * 1. 削除は、消すものが残っていないことを確かめられるまで繰り返す（{@link deleteExtraDocuments}）。
 * 2. 初期データが持つドキュメントを、初期値で上書きする。
 * 3. サンプル予約は「まだ存在しないこと」を条件に入れる（create）。訪問者の予約と同じ時間で
 *    ぶつかったら、少し待って 1. からやり直す。最後まで失敗しても、店舗は使える状態で終わる。
 *
 * 訪問者の書き込みそのものは止めていない。1. で確かめたあとに書かれて、サンプル予約と
 * ぶつからなかった予約や、スタッフによる設定の変更は、次のリセットまで残ることがある。
 * 書き込みを止めるには、予約のルールが「リセット中」の印を見る形が要るので、
 * 予約のルールを作る作業項目（#9）で検討する。
 *
 * 印を入れたら、リセット中は訪問者が書けなくなるので、ここの競合への対処
 * （削除の繰り返し、サンプル予約の create とやり直し、そのための定数とテスト）は外せる。
 *
 * @returns 入れ直したサンプル予約の数。
 */
async function resetStore(
  firestore: Firestore,
  now: Date,
  retryDelayMs: number,
): Promise<number> {
  const store = firestore.doc(`stores/${STORE_ID}`);
  for (let attempt = 1; ; attempt++) {
    const isClean = await deleteExtraDocuments(firestore, store);
    await writeSettings(firestore, store);
    if (isClean) {
      try {
        return await createSampleReservations(firestore, store, now);
      } catch (error) {
        if (!hasCode(error, GrpcStatus.ALREADY_EXISTS)) {
          throw error;
        }
      }
    }
    if (attempt === MAX_STORE_RESET_ATTEMPTS) {
      throw new Error(
        `訪問者の書き込みと ${MAX_STORE_RESET_ATTEMPTS} 回続けて重なったので、サンプル予約を入れられませんでした。` +
          '店舗の設定とスタッフの役割は初期値に戻してあります。少し待ってから、もう一度実行してください。',
      );
    }
    await sleep(retryDelayMs * attempt);
  }
}

/**
 * 初期データが持つドキュメントと、その初期値。リセットでは消さずに、初期値で上書きする。
 * 「残すドキュメント」と「書き込むドキュメント」の両方を、この一覧から決める。
 */
function initialSettings(
  store: DocumentReference,
): (readonly [DocumentReference, DocumentData])[] {
  const { id: staffMemberId, ...staffMember } = STAFF_MEMBER;
  return [
    [store, STORE],
    [store.collection('members').doc(DEMO_STAFF.uid), { role: 'staff' }],
    [store.collection('settings').doc('businessHours'), BUSINESS_HOURS],
    [store.collection('settings').doc('bookingRules'), BOOKING_RULES],
    ...MENUS.map(
      ({ id, ...menu }, index) =>
        [
          store.collection('menus').doc(id),
          {
            ...menu,
            isPublished: true,
            // 並び順（追加した順）が配列の順になるよう、1 分ずつずらす。
            createdAt: Timestamp.fromDate(addMinutes(SEED_CREATED_AT, index)),
          },
        ] as const,
    ),
    [store.collection('staffMembers').doc(staffMemberId), staffMember],
  ];
}

/**
 * 店舗の下のドキュメントのうち、初期データが持つもの（{@link initialSettings}）以外を、
 * 下にぶら下がるものごと消す。
 *
 * 削除は、ドキュメントを少しずつ調べながら進む。その途中で訪問者が予約と占有の記録を
 * 一緒に書くと、調べ終えた側に書かれた片方だけが残ることがある。
 * そこで「1 件も消すものがなかった回」が出るまで繰り返す。その回の途中で書かれたものは、
 * 両方とも残っている（片方だけ見つかっていれば、消すものがあったことになる）。
 *
 * @returns 消すものが残っていないことを確かめられたら true。書き込みが続いて確かめられなければ false。
 */
async function deleteExtraDocuments(
  firestore: Firestore,
  store: DocumentReference,
): Promise<boolean> {
  const kept = initialSettings(store).map(([doc]) => doc.path);
  for (let pass = 1; pass <= MAX_DELETE_PASSES; pass++) {
    const writer = firestore.bulkWriter();
    let deleted = 0;
    writer.onWriteResult(() => {
      deleted += 1;
    });
    const visit = async (doc: DocumentReference): Promise<void> => {
      for (const collection of await doc.listCollections()) {
        if (!kept.some((path) => path.startsWith(`${collection.path}/`))) {
          // 残すドキュメントを持たないコレクション（予約・占有の記録・休業日など）は、まとめて消す。
          await firestore.recursiveDelete(collection, writer);
          continue;
        }
        // 親のドキュメントがなく、下にだけデータが残っているものも見つかる。
        for (const child of await collection.listDocuments()) {
          if (kept.includes(child.path)) {
            await visit(child);
          } else {
            await firestore.recursiveDelete(child, writer);
          }
        }
      }
    };
    await visit(store);
    await writer.close();
    if (deleted === 0) {
      return true;
    }
  }
  return false;
}

/** 初期データが持つドキュメント（{@link initialSettings}）を、1 回の書き込みで初期値に上書きする。 */
async function writeSettings(
  firestore: Firestore,
  store: DocumentReference,
): Promise<void> {
  const batch = firestore.batch();
  for (const [doc, data] of initialSettings(store)) {
    batch.set(doc, data);
  }
  await batch.commit();
}

/**
 * サンプル予約と、その占有の記録を、1 回の書き込みで作る。
 * どれか 1 つでもすでにあれば（訪問者が同じ時間を予約していれば）、全体が失敗する。
 *
 * @returns 作ったサンプル予約の数。
 */
async function createSampleReservations(
  firestore: Firestore,
  store: DocumentReference,
  now: Date,
): Promise<number> {
  const batch = firestore.batch();
  const slots = store
    .collection('staffMembers')
    .doc(STAFF_MEMBER.id)
    .collection('slots');
  const reservations = buildSampleReservations(now);
  for (const reservation of reservations) {
    batch.create(store.collection('reservations').doc(reservation.id), {
      ...reservation.data,
      startAt: Timestamp.fromDate(reservation.data.startAt),
      endAt: Timestamp.fromDate(reservation.data.endAt),
      createdAt: Timestamp.fromDate(reservation.data.createdAt),
    });
    for (const startAt of reservation.slotStarts) {
      batch.create(slots.doc(slotId(startAt)), {
        startAt: Timestamp.fromDate(startAt),
        reservationId: reservation.id,
      });
    }
  }
  await batch.commit();
  return reservations.length;
}
