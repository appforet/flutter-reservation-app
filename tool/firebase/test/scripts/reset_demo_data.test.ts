import assert from 'node:assert/strict';
import { before, beforeEach, describe, test } from 'node:test';

import { initializeApp } from 'firebase-admin/app';
import { type Auth, getAuth } from 'firebase-admin/auth';
import {
  type DocumentData,
  type DocumentReference,
  type Firestore,
  Timestamp,
  getFirestore,
} from 'firebase-admin/firestore';

import { DEMO_STAFF, STORE_ID } from '../../src/constants.ts';
import { slotId } from '../../src/jst_time.ts';
import {
  deleteAllAccounts,
  resetDemoData,
} from '../../src/reset_demo_data.ts';
import {
  grantStaffRole,
  revokeStaffRole,
} from '../../src/staff_role_store.ts';
import {
  TEST_PROJECT_ID,
  requireAuthEmulator,
} from '../../test_support/emulator_project.ts';

const jst = (text: string) => new Date(`${text}+09:00`);
// 2026-11-12 は木曜日。翌日以降の営業する日は 13（金）・14（土）・15（日）。
const NOW = jst('2026-11-12T09:00:00');

const AUTH_EMULATOR_HOST = requireAuthEmulator();

let auth: Auth;
let firestore: Firestore;
let store: DocumentReference;

before(() => {
  const app = initializeApp({ projectId: TEST_PROJECT_ID }, 'scripts-test');
  auth = getAuth(app);
  firestore = getFirestore(app);
  store = firestore.doc(`stores/${STORE_ID}`);
});

beforeEach(async () => {
  const { users } = await auth.listUsers();
  await auth.deleteUsers(users.map((user) => user.uid));
  await firestore.recursiveDelete(store);
});

/** 店舗の下のすべてのドキュメントを、パスをキーにして読む。 */
async function dumpStore(): Promise<Record<string, DocumentData>> {
  const dump: Record<string, DocumentData> = {};
  const visit = async (doc: DocumentReference): Promise<void> => {
    const snapshot = await doc.get();
    const data = snapshot.data();
    if (data) {
      dump[doc.path] = data;
    }
    for (const collection of await doc.listCollections()) {
      // 親のドキュメントがなくても下にデータが残っていれば見つけられるよう、listDocuments を使う。
      for (const child of await collection.listDocuments()) {
        await visit(child);
      }
    }
  };
  await visit(store);
  return dump;
}

async function signInWithPassword(
  email: string,
  password: string,
): Promise<{ localId?: string }> {
  const response = await fetch(
    `http://${AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  return (await response.json()) as { localId?: string };
}

async function signUpAnonymously(): Promise<void> {
  const response = await fetch(
    `http://${AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ returnSecureToken: true }),
    },
  );
  assert.equal(response.ok, true);
}

describe('初期データの投入・リセット', () => {
  test('要件 71 の初期データが入る', async () => {
    await resetDemoData({ auth, firestore, now: NOW });

    const open = { isOpen: true, openTime: '10:00', closeTime: '19:00' };
    assert.deepEqual(
      (await store.collection('settings').doc('businessHours').get()).data(),
      {
        monday: { isOpen: false, openTime: '10:00', closeTime: '19:00' },
        tuesday: open,
        wednesday: open,
        thursday: open,
        friday: open,
        saturday: open,
        sunday: open,
      },
    );
    // 予約の決まりの設定は初期値（#112 技術的な決定 5。当日予約は開始の 2 時間前まで）。
    assert.deepEqual(
      (await store.collection('settings').doc('bookingRules').get()).data(),
      {
        slotIntervalMinutes: 30,
        bookingDaysAhead: 30,
        sameDayCutoffHours: 2,
        customerCancelDeadlineHour: 24,
      },
    );

    const menus = await store.collection('menus').orderBy('createdAt').get();
    assert.deepEqual(
      menus.docs.map((doc) => {
        const { createdAt, ...menu } = doc.data();
        assert.ok(createdAt instanceof Timestamp);
        return menu;
      }),
      [
        {
          name: '全身整体',
          durationMinutes: 60,
          priceYen: 6000,
          isPublished: true,
        },
        {
          name: '全身整体',
          durationMinutes: 90,
          priceYen: 8500,
          isPublished: true,
        },
        {
          name: '肩・首集中ケア',
          durationMinutes: 30,
          priceYen: 3500,
          isPublished: true,
        },
      ],
    );

    const staffMembers = await store.collection('staffMembers').get();
    assert.deepEqual(
      staffMembers.docs.map((doc) => doc.data()),
      [{ displayName: '院長', isActive: true }],
    );

    const members = await store.collection('members').get();
    assert.deepEqual(
      members.docs.map((doc) => [doc.id, doc.data()]),
      [[DEMO_STAFF.uid, { role: 'staff' }]],
    );
    assert.equal(typeof (await store.get()).data()?.name, 'string');
  });

  test('翌日以降の数日にサンプル予約が 4 件入り、それぞれの占有の記録がある', async () => {
    await resetDemoData({ auth, firestore, now: NOW });

    const reservations = await store
      .collection('reservations')
      .orderBy('startAt')
      .get();
    // 「これからの予約は 1 人 3 件まで」（要件 21）を超えないよう、お客さんは 2 人。
    const countByCustomer = new Map<string, number>();
    for (const doc of reservations.docs) {
      const { customerUid, customerName } = doc.data();
      const key = `${customerUid} ${customerName}`;
      countByCustomer.set(key, (countByCustomer.get(key) ?? 0) + 1);
    }
    assert.deepEqual(
      [...countByCustomer].sort(),
      [
        ['sample-customer-1 山田 花子', 2],
        ['sample-customer-2 佐藤 健一', 2],
      ],
    );

    assert.deepEqual(
      reservations.docs.map((doc) => {
        const data = doc.data();
        return [
          data.menuName,
          data.durationMinutes,
          data.startAt.toDate(),
          data.endAt.toDate(),
        ];
      }),
      [
        ['全身整体', 60, jst('2026-11-13T10:00:00'), jst('2026-11-13T11:00:00')],
        [
          '肩・首集中ケア',
          30,
          jst('2026-11-13T14:00:00'),
          jst('2026-11-13T14:30:00'),
        ],
        ['全身整体', 90, jst('2026-11-14T11:00:00'), jst('2026-11-14T12:30:00')],
        ['全身整体', 60, jst('2026-11-15T15:30:00'), jst('2026-11-15T16:30:00')],
      ],
    );

    const [staffMember] = (await store.collection('staffMembers').get()).docs;
    assert.ok(staffMember);
    const menuIds = (await store.collection('menus').get()).docs.map(
      (doc) => doc.id,
    );
    for (const doc of reservations.docs) {
      const data = doc.data();
      assert.equal(data.status, 'booked');
      assert.equal(data.staffMemberId, staffMember.id);
      assert.ok(menuIds.includes(data.menuId));
      assert.ok(data.createdAt instanceof Timestamp);
      // サンプル予約の持ち主は Auth に存在しない。
      await assert.rejects(auth.getUser(data.customerUid), {
        code: 'auth/user-not-found',
      });
    }

    // 占有の記録は、各予約の 30 分ごとに 1 件。ID は開始時刻の Unix 時間の秒数。
    const expectedSlots: Record<string, DocumentData> = {};
    for (const doc of reservations.docs) {
      const { startAt, durationMinutes } = doc.data();
      for (let minutes = 0; minutes < durationMinutes; minutes += 30) {
        const seconds = startAt.seconds + minutes * 60;
        expectedSlots[String(seconds)] = {
          startAt: new Timestamp(seconds, 0),
          reservationId: doc.id,
        };
      }
    }
    const slots = await staffMember.ref.collection('slots').get();
    assert.deepEqual(
      Object.fromEntries(slots.docs.map((doc) => [doc.id, doc.data()])),
      expectedSlots,
    );
    assert.equal(slots.size, 8);
  });

  test('2 回続けて実行しても、データが二重にならず同じ状態になる', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    const first = await dumpStore();
    const firstUsers = (await auth.listUsers()).users.map((user) => user.uid);

    await resetDemoData({ auth, firestore, now: NOW });

    assert.deepEqual(await dumpStore(), first);
    assert.deepEqual(
      (await auth.listUsers()).users.map((user) => user.uid),
      firstUsers,
    );
  });

  test('予約・占有の記録・休業日・変えられた設定・プロフィールと次の会員番号が消えて、初期データに戻る', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    const initial = await dumpStore();

    await store.collection('reservations').doc('visitor-reservation').set({
      status: 'booked',
    });
    await store
      .collection('staffMembers')
      .doc('incho')
      .collection('slots')
      .doc('1794445200')
      .set({ reservationId: 'visitor-reservation' });
    await store.collection('dateOverrides').doc('2026-11-25').set({
      date: '2026-11-25',
      isClosed: true,
    });
    await store.collection('menus').doc('added-by-visitor').set({ name: 'x' });
    await store.collection('menus').doc('zenshin-60').update({
      isPublished: false,
      imageKey: 'legs',
    });
    await store.collection('settings').doc('businessHours').update({
      'tuesday.isOpen': false,
    });
    await store.collection('settings').doc('bookingRules').set({
      slotIntervalMinutes: 60,
      bookingDaysAhead: 90,
      sameDayCutoffHours: 3,
      customerCancelDeadlineHour: 12,
    });
    await store.collection('staffMembers').doc('another').set({
      displayName: '別の担当者',
      isActive: true,
    });
    await store.collection('members').doc('intruder').set({ role: 'staff' });
    // お客さんのプロフィールと次の会員番号（#134 要件 43）。
    await store.collection('customers').doc('visitor').set({
      memberNumber: 1,
      lastName: 'ゲスト',
      firstName: 'A1B2',
    });
    await store.collection('counters').doc('memberNumber').set({ next: 2 });
    // 親のドキュメントがないものと、初期データのドキュメントの下に足されたもの。
    await store.collection('staffMembers').doc('ghost').collection('slots').doc('1').set({ reservationId: 'x' });
    await store.collection('menus').doc('zenshin-60').collection('extra').doc('x').set({ a: 1 });
    await store.collection('members').doc(DEMO_STAFF.uid).set({ role: 'staff', extra: true });
    await store.set({ name: '書き換えられた店舗名' });

    await resetDemoData({ auth, firestore, now: NOW });

    assert.deepEqual(await dumpStore(), initial);
    // 会員番号は 000001 からやり直す（次の会員番号のドキュメントがない）。
    assert.equal((await store.collection('customers').get()).size, 0);
    assert.equal(
      (await store.collection('counters').doc('memberNumber').get()).exists,
      false,
    );
  });

  test('匿名アカウントとデモ用スタッフ以外のアカウントが削除される', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    await signUpAnonymously();
    await auth.createUser({ email: 'someone@example.com', password: 'secret1' });
    assert.equal((await auth.listUsers()).users.length, 3);

    const result = await resetDemoData({ auth, firestore, now: NOW });

    assert.deepEqual(
      (await auth.listUsers()).users.map((user) => user.uid),
      [DEMO_STAFF.uid],
    );
    assert.equal(result.deletedAccounts, 2);
  });

  test('一括削除の上限を超える数のアカウントも、何回かに分けてすべて削除される', async () => {
    for (let i = 0; i < 5; i++) {
      await signUpAnonymously();
    }

    // 一覧も 2 件ずつ取るので、ページ送り（pageToken）を通る。
    const listedPageTokens: (string | undefined)[] = [];
    const countingAuth = withOverrides(auth, {
      listUsers: (maxResults, pageToken) => {
        listedPageTokens.push(pageToken);
        return auth.listUsers(maxResults, pageToken);
      },
    });

    const deleted = await deleteAllAccounts(countingAuth, {
      batchSize: 2,
      intervalMs: 0,
    });

    assert.equal(deleted, 5);
    assert.equal((await auth.listUsers()).users.length, 0);
    assert.ok(listedPageTokens.length >= 3);
    assert.ok(listedPageTokens.slice(1).every((token) => token !== undefined));
  });

  test('デモ用スタッフアカウントの作成に一度失敗しても、やり直して作る', async () => {
    const { auth: flakyAuth, calls } = failingCreateUser(1);

    await resetDemoData({
      auth: flakyAuth,
      firestore,
      now: NOW,
      retryDelayMs: 0,
    });

    assert.equal(calls(), 2);
    const signedIn = await signInWithPassword(
      DEMO_STAFF.email,
      DEMO_STAFF.password,
    );
    assert.equal(signedIn.localId, DEMO_STAFF.uid);
  });

  test('作成より前の手順（メールアドレスの持ち主の確認）で一度失敗しても、やり直して作る', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    let lookups = 0;
    const flakyAuth = withOverrides(auth, {
      getUserByEmail: async (email) => {
        lookups += 1;
        if (lookups === 1) {
          throw new Error('一時的なエラー');
        }
        return auth.getUserByEmail(email);
      },
    });

    await resetDemoData({
      auth: flakyAuth,
      firestore,
      now: NOW,
      retryDelayMs: 0,
    });

    assert.equal(lookups, 2);
    const signedIn = await signInWithPassword(
      DEMO_STAFF.email,
      DEMO_STAFF.password,
    );
    assert.equal(signedIn.localId, DEMO_STAFF.uid);
  });

  test('アカウントに触れる前の失敗（接続できないなど）は、やり直さずに、元のエラーをそのまま伝える', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    let attempts = 0;
    const unreachableAuth = withOverrides(auth, {
      deleteUser: async () => {
        attempts += 1;
        throw new Error('接続できない');
      },
    });

    await assert.rejects(
      resetDemoData({
        auth: unreachableAuth,
        firestore,
        now: NOW,
        retryDelayMs: 0,
      }),
      (error: Error) => error.message === '接続できない',
    );

    assert.equal(attempts, 1);
    assert.equal((await auth.getUser(DEMO_STAFF.uid)).email, DEMO_STAFF.email);
  });

  test('デモ用スタッフアカウントを作れないままなら、ほかのデータに手を付けずに、アカウントがないことを伝えて止まる', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    const initial = await dumpStore();
    await signUpAnonymously();
    const { auth: brokenAuth } = failingCreateUser(Infinity);

    await assert.rejects(
      resetDemoData({
        auth: brokenAuth,
        firestore,
        now: NOW,
        retryDelayMs: 0,
      }),
      /デモ用スタッフアカウントがなく.*ほかのアカウントと店舗のデータには手を付けていません/,
    );

    assert.equal((await auth.listUsers()).users.length, 1);
    assert.deepEqual(await dumpStore(), initial);
  });

  test('作れずに止まるとき、メールアドレスを使っていた別のアカウントを削除していれば、そのことを伝える', async () => {
    await auth.createUser({ email: DEMO_STAFF.email, password: 'squatter' });
    const { auth: brokenAuth } = failingCreateUser(Infinity);

    await assert.rejects(
      resetDemoData({
        auth: brokenAuth,
        firestore,
        now: NOW,
        retryDelayMs: 0,
      }),
      /別のアカウント 1 件は、削除済みです/,
    );
  });

  test('デモ用スタッフアカウントがなければ作られ、初期値でログインできる', async () => {
    await resetDemoData({ auth, firestore, now: NOW });

    const signedIn = await signInWithPassword(
      DEMO_STAFF.email,
      DEMO_STAFF.password,
    );
    assert.equal(signedIn.localId, DEMO_STAFF.uid);
    assert.equal(
      (await auth.getUser(DEMO_STAFF.uid)).displayName,
      DEMO_STAFF.displayName,
    );
  });

  test('デモ用スタッフアカウントに加えられた変更が、すべて初期状態に戻る', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    await auth.updateUser(DEMO_STAFF.uid, {
      email: 'changed@example.com',
      password: 'changed-password',
      displayName: '書き換えられた名前',
      photoURL: 'https://example.com/photo.png',
      disabled: true,
    });
    await auth.setCustomUserClaims(DEMO_STAFF.uid, { admin: true });
    // 空いた初期値のメールアドレスを、別のアカウントが取っていても戻せる。
    await auth.createUser({ email: DEMO_STAFF.email, password: 'squatter' });

    await resetDemoData({ auth, firestore, now: NOW });

    const user = await auth.getUser(DEMO_STAFF.uid);
    assert.equal(user.email, DEMO_STAFF.email);
    assert.equal(user.displayName, DEMO_STAFF.displayName);
    assert.equal(user.photoURL, undefined);
    assert.equal(user.customClaims, undefined);
    assert.equal(user.disabled, false);
    assert.deepEqual(
      user.providerData.map((provider) => provider.providerId),
      ['password'],
    );
    const signedIn = await signInWithPassword(
      DEMO_STAFF.email,
      DEMO_STAFF.password,
    );
    assert.equal(signedIn.localId, DEMO_STAFF.uid);
  });

  test('削除されたデモ用スタッフアカウントが、同じ UID で作り直される', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    await auth.deleteUser(DEMO_STAFF.uid);

    await resetDemoData({ auth, firestore, now: NOW });

    assert.equal(
      (await auth.getUser(DEMO_STAFF.uid)).email,
      DEMO_STAFF.email,
    );
  });

  test('ほかのアカウントの削除が途中で失敗しても、デモ用スタッフは初期値でログインできる', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    await auth.updateUser(DEMO_STAFF.uid, { password: 'changed-password' });
    await signUpAnonymously();
    const failingAuth = withOverrides(auth, {
      deleteUsers: async () => {
        throw new Error('一括削除に失敗した');
      },
    });

    await assert.rejects(
      resetDemoData({ auth: failingAuth, firestore, now: NOW }),
      /一括削除に失敗した/,
    );

    const signedIn = await signInWithPassword(
      DEMO_STAFF.email,
      DEMO_STAFF.password,
    );
    assert.equal(signedIn.localId, DEMO_STAFF.uid);
    const member = await store.collection('members').doc(DEMO_STAFF.uid).get();
    assert.deepEqual(member.data(), { role: 'staff' });
  });

  test('リセットの間、スタッフの役割と店舗の設定がなくなる時間がない', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    const settingsPaths = Object.keys(await dumpStore()).filter(
      (path) => !isReservationData(path),
    );

    // 削除と書き込みのたびに、設定とスタッフの役割がそろっているかを見る。
    const missing: string[] = [];
    const check = async () => {
      const dump = await dumpStore();
      missing.push(...settingsPaths.filter((path) => !(path in dump)));
    };
    const watchingFirestore = withOverrides(firestore, {
      recursiveDelete: async (...args) => {
        await check();
        await firestore.recursiveDelete(...args);
        await check();
      },
      batch: () => {
        const batch = firestore.batch();
        return withOverrides(batch, {
          commit: async () => {
            await check();
            const result = await batch.commit();
            await check();
            return result;
          },
        });
      },
    });

    await resetDemoData({ auth, firestore: watchingFirestore, now: NOW });

    assert.deepEqual(missing, []);
  });

  test('削除の途中で書かれて片方だけ残った予約も消して、初期状態にする', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    const initial = await dumpStore();

    // 予約の一覧を調べ終えたあとに訪問者の予約が書かれ、占有の記録のほうだけが
    // 同じ回で消えた状況を作る（最初の 1 件を消した直後に、予約だけを書く）。
    let deletes = 0;
    const racingFirestore = withOverrides(firestore, {
      recursiveDelete: async (...args) => {
        await firestore.recursiveDelete(...args);
        deletes += 1;
        if (deletes === 1) {
          await store.collection('reservations').doc('visitor').set({
            status: 'booked',
          });
        }
      },
    });

    await resetDemoData({ auth, firestore: racingFirestore, now: NOW });

    assert.deepEqual(await dumpStore(), initial);
  });

  test('消すものがないことを確かめた直後に訪問者がサンプル予約と同じ時間を予約したら、やり直して初期状態にする', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    const initial = await dumpStore();

    let collisions = 0;
    const racingFirestore = beforeSampleReservations(async () => {
      if (collisions === 0) {
        collisions += 1;
        await writeVisitorReservation(jst('2026-11-13T10:00:00'));
      }
    });

    await resetDemoData({
      auth,
      firestore: racingFirestore,
      now: NOW,
      retryDelayMs: 0,
    });

    assert.equal(collisions, 1);
    assert.deepEqual(await dumpStore(), initial);
  });

  test('何度やり直してもぶつかるときは失敗するが、店舗の設定とスタッフの役割は入っている', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    const initial = await dumpStore();

    const racingFirestore = beforeSampleReservations(() =>
      writeVisitorReservation(jst('2026-11-13T10:00:00')),
    );

    await assert.rejects(
      resetDemoData({
        auth,
        firestore: racingFirestore,
        now: NOW,
        retryDelayMs: 0,
      }),
      /サンプル予約を入れられませんでした/,
    );

    const dump = await dumpStore();
    const isSample = isReservationData;
    // 設定とスタッフの役割は初期状態と同じ。
    assert.deepEqual(
      Object.fromEntries(
        Object.entries(dump).filter(([path]) => !isSample(path)),
      ),
      Object.fromEntries(
        Object.entries(initial).filter(([path]) => !isSample(path)),
      ),
    );
    // 残っているのは訪問者の予約と占有の記録だけで、サンプル予約は 1 件も入っていない。
    assert.deepEqual(
      Object.keys(dump).filter(isSample).sort(),
      [
        store.collection('reservations').doc('visitor').path,
        inchoSlot(jst('2026-11-13T10:00:00')).path,
      ].sort(),
    );
  });
});

/** `createUser` が最初の `failures` 回だけ失敗する Auth を返す。 */
function failingCreateUser(failures: number): {
  auth: Auth;
  calls: () => number;
} {
  let calls = 0;
  const proxy = withOverrides(auth, {
    createUser: async (properties) => {
      calls += 1;
      if (calls <= failures) {
        throw new Error('一時的なエラー');
      }
      return auth.createUser(properties);
    },
  });
  return { auth: proxy, calls: () => calls };
}

/**
 * `target` のメソッドのうち、`overrides` に書いたものだけを差し替えたものを返す。
 * 途中の失敗や、処理の間に割り込む書き込みを作るために使う。
 */
function withOverrides<T extends object>(target: T, overrides: Partial<T>): T {
  return new Proxy(target, {
    get(original, property) {
      if (Object.hasOwn(overrides, property)) {
        return Reflect.get(overrides, property);
      }
      const value = Reflect.get(original, property, original);
      return typeof value === 'function' ? value.bind(original) : value;
    },
  });
}

function inchoSlot(startAt: Date): DocumentReference {
  return store
    .collection('staffMembers')
    .doc('incho')
    .collection('slots')
    .doc(slotId(startAt));
}

/** 訪問者が、予約と占有の記録を一緒に書く。 */
async function writeVisitorReservation(startAt: Date): Promise<void> {
  const batch = firestore.batch();
  batch.set(store.collection('reservations').doc('visitor'), {
    status: 'booked',
  });
  batch.set(inchoSlot(startAt), { reservationId: 'visitor' });
  await batch.commit();
}

/** 予約か、占有の記録のパスかどうか。 */
function isReservationData(path: string): boolean {
  return path.includes('/reservations/') || path.includes('/slots/');
}

/**
 * サンプル予約を入れる直前（消すものがないことを確かめて、設定を上書きしたあと）に
 * `hook` を呼ぶ Firestore を返す。訪問者がその間に予約した状況を作るために使う。
 *
 * サンプル予約の書き込みは、「まだ存在しないこと」を条件にする（create を使う）一括書き込みで見分ける。
 */
function beforeSampleReservations(hook: () => Promise<void>): Firestore {
  return withOverrides(firestore, {
    batch: () => {
      const batch = firestore.batch();
      let hasCreate = false;
      return withOverrides(batch, {
        create: (ref, data) => {
          hasCreate = true;
          return batch.create(ref, data);
        },
        commit: async () => {
          if (hasCreate) {
            await hook();
          }
          return batch.commit();
        },
      });
    },
  });
}

describe('スタッフの役割の付与・解除', () => {
  test('指定したアカウントのメンバーのドキュメントを作る・消す', async () => {
    const { uid } = await auth.createUser({
      email: 'new-staff@example.com',
      password: 'secret1',
    });
    const member = store.collection('members').doc(uid);

    await grantStaffRole({ auth, firestore, uid });
    assert.deepEqual((await member.get()).data(), { role: 'staff' });

    await revokeStaffRole({ firestore, uid });
    assert.equal((await member.get()).exists, false);
  });

  test('役割が付いていないアカウントの解除は、エラーにする（UID の打ち間違いに気づける）', async () => {
    await store.collection('members').doc('real-staff').set({ role: 'staff' });

    await assert.rejects(
      revokeStaffRole({ firestore, uid: 'real-stafg' }),
      /スタッフの役割が付いていません/,
    );

    const members = await store.collection('members').listDocuments();
    assert.deepEqual(
      members.map((member) => member.id),
      ['real-staff'],
    );
  });

  test('Auth に存在しないアカウントには付与しない', async () => {
    await assert.rejects(
      grantStaffRole({ auth, firestore, uid: 'no-such-user' }),
      { code: 'auth/user-not-found' },
    );
    const members = await store.collection('members').get();
    assert.equal(members.size, 0);
  });

  test('ドキュメントの ID にできない UID は受け付けない', async () => {
    await store.collection('members').doc('x').collection('slots').doc('y').set({
      keep: true,
    });

    for (const uid of ['x/slots/y', '', '.', '..', '__reserved__']) {
      await assert.rejects(revokeStaffRole({ firestore, uid }), /UID/);
      await assert.rejects(grantStaffRole({ auth, firestore, uid }), /UID/);
    }

    const untouched = await store
      .collection('members')
      .doc('x')
      .collection('slots')
      .doc('y')
      .get();
    assert.equal(untouched.exists, true);
  });
});
