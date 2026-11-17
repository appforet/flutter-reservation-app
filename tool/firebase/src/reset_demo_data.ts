import { setTimeout as sleep } from 'node:timers/promises';

import type { Auth } from 'firebase-admin/auth';
import {
  type DocumentReference,
  type Firestore,
  Timestamp,
} from 'firebase-admin/firestore';

import { DEMO_STAFF, STORE_ID } from './constants.ts';
import { addMinutes, slotId } from './jst_time.ts';
import {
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
/** 店舗のデータの入れ直しを、訪問者の書き込みとぶつかったときにやり直す回数の上限。 */
const MAX_STORE_RESET_ATTEMPTS = 3;
/** Firestore の「すでに存在する」のエラーコード（gRPC の ALREADY_EXISTS）。 */
const ALREADY_EXISTS = 6;

export interface ResetResult {
  /** 削除したアカウントの数（デモ用スタッフアカウントを除く）。 */
  readonly deletedAccounts: number;
  /** 入れ直したサンプル予約の数。 */
  readonly sampleReservations: number;
}

/**
 * デモを初期状態に戻す（仕様書の要件 70・71）。何度実行しても同じ状態になる。
 *
 * @param params.now 現在時刻。サンプル予約を入れる日を決める。
 */
export async function resetDemoData({
  auth,
  firestore,
  now = new Date(),
}: {
  auth: Auth;
  firestore: Firestore;
  now?: Date;
}): Promise<ResetResult> {
  const hadDemoStaff = await accountExists(auth, DEMO_STAFF.uid);
  const deleted = await deleteAllAccounts(auth);
  await createDemoStaffAccount(auth);
  const sampleReservations = await resetStore(firestore, now);
  return {
    deletedAccounts: deleted - (hadDemoStaff ? 1 : 0),
    sampleReservations,
  };
}

/**
 * アカウントをすべて削除する（匿名アカウントも、デモ用スタッフアカウントも）。
 *
 * @returns 削除したアカウントの数。
 */
export async function deleteAllAccounts(
  auth: Auth,
  {
    batchSize = AUTH_BATCH_SIZE,
    intervalMs = AUTH_DELETE_INTERVAL_MS,
  }: { batchSize?: number; intervalMs?: number } = {},
): Promise<number> {
  const uids: string[] = [];
  let pageToken: string | undefined;
  do {
    const page = await auth.listUsers(AUTH_BATCH_SIZE, pageToken);
    uids.push(...page.users.map((user) => user.uid));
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

async function accountExists(auth: Auth, uid: string): Promise<boolean> {
  const { users } = await auth.getUsers([{ uid }]);
  return users.length > 0;
}

/**
 * デモ用スタッフアカウントを、同じ UID で作り直す。
 *
 * 公開された認証情報で変えられるのは、メールアドレス・パスワード・表示名だけではない
 * （写真の URL、ほかのログイン方法の追加など）。項目ごとに戻すと漏れが出るので、
 * 削除して作り直すことで、アカウント全体を決まった状態にする。
 * 作り直すと、それまでのログイン状態は次のトークンの更新（最大 1 時間）で切れる。
 */
async function createDemoStaffAccount(auth: Auth): Promise<void> {
  const { uid, email, password, displayName } = DEMO_STAFF;
  await auth.createUser({ uid, email, password, displayName });
}

/**
 * 店舗の下のデータをすべて消して、初期データとサンプル予約を入れ直す。
 *
 * 削除と入れ直しは 1 回の書き込みにできない。その間に訪問者（トークンがまだ有効な人）が
 * 書いたデータを黙って上書きすると、予約と占有の記録が食い違う。そこで入れ直しは
 * 「まだ存在しないこと」を条件にし（create）、ぶつかったら削除からやり直す。
 *
 * @returns 入れ直したサンプル予約の数。
 */
async function resetStore(firestore: Firestore, now: Date): Promise<number> {
  const store = firestore.doc(`stores/${STORE_ID}`);
  for (let attempt = 1; ; attempt++) {
    // 予約・占有の記録・設定・メンバーを、店舗ごとまとめて消す。
    await firestore.recursiveDelete(store);
    try {
      return await createInitialData(firestore, store, now);
    } catch (error) {
      if (!isAlreadyExists(error) || attempt === MAX_STORE_RESET_ATTEMPTS) {
        throw error;
      }
    }
  }
}

/** 初期データとサンプル予約を、1 回の書き込みで作る。どれか 1 つでもすでにあれば全体が失敗する。 */
async function createInitialData(
  firestore: Firestore,
  store: DocumentReference,
  now: Date,
): Promise<number> {
  const batch = firestore.batch();
  batch.create(store, STORE);
  batch.create(store.collection('members').doc(DEMO_STAFF.uid), {
    role: 'staff',
  });
  batch.create(
    store.collection('settings').doc('businessHours'),
    BUSINESS_HOURS,
  );
  MENUS.forEach(({ id, ...menu }, index) => {
    batch.create(store.collection('menus').doc(id), {
      ...menu,
      isPublished: true,
      // 並び順（追加した順）が配列の順になるよう、1 分ずつずらす。
      createdAt: Timestamp.fromDate(addMinutes(SEED_CREATED_AT, index)),
    });
  });
  const { id: staffMemberId, ...staffMember } = STAFF_MEMBER;
  const staffMemberRef = store.collection('staffMembers').doc(staffMemberId);
  batch.create(staffMemberRef, staffMember);

  const reservations = buildSampleReservations(now);
  for (const reservation of reservations) {
    batch.create(store.collection('reservations').doc(reservation.id), {
      ...reservation.data,
      startAt: Timestamp.fromDate(reservation.data.startAt),
      endAt: Timestamp.fromDate(reservation.data.endAt),
      createdAt: Timestamp.fromDate(reservation.data.createdAt),
    });
    for (const startAt of reservation.slotStarts) {
      batch.create(staffMemberRef.collection('slots').doc(slotId(startAt)), {
        startAt: Timestamp.fromDate(startAt),
        reservationId: reservation.id,
      });
    }
  }
  await batch.commit();
  return reservations.length;
}

function isAlreadyExists(error: unknown): boolean {
  return (
    error instanceof Error && 'code' in error && error.code === ALREADY_EXISTS
  );
}
