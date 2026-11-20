import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';

import {
  type RulesTestEnvironment,
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  limit,
  orderBy,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  setLogLevel,
  Timestamp,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

import { STORE_ID } from '../../src/constants.ts';
import { TEST_PROJECT_ID } from '../../test_support/emulator_project.ts';

// 予約の作成と、占有の記録の作成（技術的な決定 50・51、テスト方針 6）。

const STAFF_UID = 'staff-uid';
const CUSTOMER_UID = 'customer-uid';
const OTHER_CUSTOMER_UID = 'other-customer-uid';
const STORE_PATH = `stores/${STORE_ID}`;
const STAFF_MEMBER_ID = 'incho';
const MENUS = {
  'zenshin-60': { name: '全身整体', durationMinutes: 60, priceYen: 6000 },
  'kata-30': { name: '肩こり集中', durationMinutes: 30, priceYen: 3500 },
  'long-120': { name: 'じっくり全身整体', durationMinutes: 120, priceYen: 11000 },
} as const;
type MenuId = keyof typeof MENUS;

// 日本時間 2026-11-13 10:00。
const START = new Date('2026-11-13T10:00:00+09:00');

/** ルールのテスト用の Firestore（SDK の Firestore と同じように使える）。 */
type TestFirestore = ReturnType<
  ReturnType<RulesTestEnvironment['authenticatedContext']>['firestore']
>;

let testEnv: RulesTestEnvironment;

before(async () => {
  setLogLevel('silent');
  testEnv = await initializeTestEnvironment({
    projectId: TEST_PROJECT_ID,
    firestore: {
      rules: readFileSync(
        new URL('../../../../firestore.rules', import.meta.url),
        'utf8',
      ),
    },
  });
});

after(async () => {
  await testEnv.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await asAdmin(async (db) => {
    await setDoc(doc(db, STORE_PATH), { name: 'テスト整体院' });
    await setDoc(doc(db, `${STORE_PATH}/members/${STAFF_UID}`), {
      role: 'staff',
    });
    await setDoc(doc(db, `${STORE_PATH}/staffMembers/${STAFF_MEMBER_ID}`), {
      displayName: '院長',
      isActive: true,
    });
    await setDoc(doc(db, `${STORE_PATH}/staffMembers/kyushoku`), {
      displayName: '休職中',
      isActive: false,
    });
    for (const [id, menu] of Object.entries(MENUS)) {
      await setDoc(doc(db, `${STORE_PATH}/menus/${id}`), {
        ...menu,
        isPublished: true,
        createdAt: Timestamp.fromDate(new Date('2026-01-01T00:00:00+09:00')),
      });
    }
  });
});

function asAdmin(
  callback: (db: TestFirestore) => Promise<unknown>,
): Promise<void> {
  return testEnv.withSecurityRulesDisabled(async (context) => {
    await callback(context.firestore());
  });
}

const dbOf = (uid: string) => testEnv.authenticatedContext(uid).firestore();
const customerDb = () => dbOf(CUSTOMER_UID);

const slotIdOf = (start: Date) => String(start.getTime() / 1000);
const slotPath = (staffMemberId: string, start: Date) =>
  `${STORE_PATH}/staffMembers/${staffMemberId}/slots/${slotIdOf(start)}`;
const addMinutes = (date: Date, minutes: number) =>
  new Date(date.getTime() + minutes * 60 * 1000);

/** 予約本体の中身（アプリが書くものと同じ形）。 */
function reservationData(
  overrides: Record<string, unknown> = {},
  menuId: MenuId = 'zenshin-60',
): Record<string, unknown> {
  const menu = MENUS[menuId];
  return {
    customerUid: CUSTOMER_UID,
    customerName: 'ゲスト-A1B2',
    staffMemberId: STAFF_MEMBER_ID,
    menuId,
    menuName: menu.name,
    durationMinutes: menu.durationMinutes,
    priceYen: menu.priceYen,
    startAt: Timestamp.fromDate(START),
    endAt: Timestamp.fromDate(addMinutes(START, menu.durationMinutes)),
    status: 'booked',
    createdAt: serverTimestamp(),
    ...overrides,
  };
}

/** 占有の記録の開始時刻（30 分ずつ）。 */
function slotStarts(start: Date, minutes: number): Date[] {
  const result: Date[] = [];
  for (let m = 0; m < minutes; m += 30) result.push(addMinutes(start, m));
  return result;
}

/**
 * 予約本体と占有の記録を 1 回の書き込みで作る（アプリと同じく、ID を先に決める）。
 * 占有の記録の時刻・担当者・予約 ID は、[options] で変えられる。
 */
function createReservation(
  db: TestFirestore,
  {
    data = reservationData(),
    reservationId = doc(collection(db, `${STORE_PATH}/reservations`)).id,
    slots,
    slotStaffMemberId = STAFF_MEMBER_ID,
    slotReservationId,
  }: {
    data?: Record<string, unknown>;
    reservationId?: string;
    slots?: Date[];
    slotStaffMemberId?: string;
    slotReservationId?: string;
  } = {},
): Promise<void> {
  const batch = writeBatch(db);
  batch.set(doc(db, `${STORE_PATH}/reservations/${reservationId}`), data);
  const starts =
    slots ??
    slotStarts(
      (data.startAt as Timestamp).toDate(),
      data.durationMinutes as number,
    );
  for (const start of starts) {
    batch.set(doc(db, slotPath(slotStaffMemberId, start)), {
      startAt: Timestamp.fromDate(start),
      reservationId: slotReservationId ?? reservationId,
    });
  }
  return batch.commit();
}

describe('予約の作成', () => {
  test('お客さんは、予約本体と所要時間ぶんの占有の記録を 1 回の書き込みで作れる', async () => {
    await assertSucceeds(createReservation(customerDb()));
    await assertSucceeds(
      createReservation(customerDb(), {
        data: reservationData(
          {
            startAt: Timestamp.fromDate(addMinutes(START, 120)),
            endAt: Timestamp.fromDate(addMinutes(START, 150)),
          },
          'kata-30',
        ),
      }),
    );
  });

  test('最も長いメニュー（120 分）の予約の作成が、ルールの読み込みの上限を超えずに成功する（トランザクション）', async () => {
    const db = customerDb();
    const reservationRef = doc(collection(db, `${STORE_PATH}/reservations`));
    const starts = slotStarts(START, 120);
    await assertSucceeds(
      runTransaction(db, async (transaction) => {
        // アプリと同じく、占有の記録がないことを読んで確かめてから書く。
        for (const start of starts) {
          await transaction.get(doc(db, slotPath(STAFF_MEMBER_ID, start)));
        }
        transaction.set(reservationRef, reservationData({}, 'long-120'));
        for (const start of starts) {
          transaction.set(doc(db, slotPath(STAFF_MEMBER_ID, start)), {
            startAt: Timestamp.fromDate(start),
            reservationId: reservationRef.id,
          });
        }
      }),
    );
  });

  test('二重予約が拒否される（同じ担当者の同じ時間の占有の記録がすでにある）', async () => {
    await assertSucceeds(createReservation(customerDb()));
    // 別のお客さんが、30 分ずらして重なる時間を予約する。
    const overlapping = addMinutes(START, 30);
    await assertFails(
      createReservation(dbOf(OTHER_CUSTOMER_UID), {
        data: reservationData({
          customerUid: OTHER_CUSTOMER_UID,
          startAt: Timestamp.fromDate(overlapping),
          endAt: Timestamp.fromDate(addMinutes(overlapping, 60)),
        }),
      }),
    );
    // 同じお客さんが、同じ時間をもう一度予約する。
    await assertFails(createReservation(customerDb()));
  });

  test('占有の記録なしの予約を作れない', async () => {
    await assertFails(createReservation(customerDb(), { slots: [] }));
    await assertFails(
      setDoc(
        doc(customerDb(), `${STORE_PATH}/reservations/no-slots`),
        reservationData(),
      ),
    );
  });

  test('所要時間と占有の記録の数・時刻が合わない予約を作れない', async () => {
    // 60 分なのに 1 件だけ。
    await assertFails(createReservation(customerDb(), { slots: [START] }));
    // 30 分ずれた時刻の 2 件。
    await assertFails(
      createReservation(customerDb(), {
        slots: slotStarts(addMinutes(START, 30), 60),
      }),
    );
    // 予約の時間の外の記録を足す（30 分の予約に、次の 30 分の記録）。
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({}, 'kata-30'),
        slots: slotStarts(START, 60),
      }),
    );
  });

  test('占有の記録が別の予約を指していると、予約を作れない', async () => {
    await assertFails(
      createReservation(customerDb(), { slotReservationId: 'other-reservation' }),
    );
  });

  test('所要時間がメニューと合わない予約を作れない', async () => {
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({
          durationMinutes: 30,
          endAt: Timestamp.fromDate(addMinutes(START, 30)),
        }),
      }),
    );
    // 存在しないメニュー。
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({ menuId: 'no-such-menu' }),
      }),
    );
  });

  test('名前・料金がメニューと合わない予約や、非公開のメニューの予約を作れない', async () => {
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({ priceYen: 0 }),
      }),
    );
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({ menuName: '任意の名前' }),
      }),
    );
    await asAdmin((db) =>
      updateDoc(doc(db, `${STORE_PATH}/menus/zenshin-60`), {
        isPublished: false,
      }),
    );
    await assertFails(createReservation(customerDb()));
  });

  test('endAt が startAt と所要時間に合わない予約を作れない', async () => {
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({
          endAt: Timestamp.fromDate(addMinutes(START, 90)),
        }),
      }),
    );
  });

  test('開始時刻が 30 分の区切りにない予約を作れない', async () => {
    const start = addMinutes(START, 10);
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({
          startAt: Timestamp.fromDate(start),
          endAt: Timestamp.fromDate(addMinutes(start, 60)),
        }),
      }),
    );
  });

  test('存在しない担当者や isActive が false の担当者で予約を作れない', async () => {
    for (const staffMemberId of ['no-such-staff', 'kyushoku']) {
      await assertFails(
        createReservation(customerDb(), {
          data: reservationData({ staffMemberId }),
          slotStaffMemberId: staffMemberId,
        }),
      );
    }
  });

  test('予約の staffMemberId と違う担当者の下に占有の記録を作れない', async () => {
    await assertFails(
      createReservation(customerDb(), { slotStaffMemberId: 'kyushoku' }),
    );
  });

  test('customerUid が自分以外の予約を作れない', async () => {
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({ customerUid: OTHER_CUSTOMER_UID }),
      }),
    );
  });

  test('スタッフのアカウントでは予約を作れない', async () => {
    await assertFails(
      createReservation(dbOf(STAFF_UID), {
        data: reservationData({ customerUid: STAFF_UID }),
      }),
    );
  });

  test('ログインしていなければ予約を作れない', async () => {
    await assertFails(
      createReservation(testEnv.unauthenticatedContext().firestore()),
    );
  });

  test('予約済み以外の状態や、サーバーの時刻ではない createdAt の予約を作れない', async () => {
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({ status: 'cancelled' }),
      }),
    );
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({
          createdAt: Timestamp.fromDate(new Date('2026-11-01T00:00:00+09:00')),
        }),
      }),
    );
  });

  test('決められた項目以外を含む予約や、項目が欠けた予約を書けない', async () => {
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({ note: '余分な項目' }),
      }),
    );
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({ cancelledBy: 'customer' }),
      }),
    );
    const { customerName: _, ...withoutName } = reservationData();
    await assertFails(createReservation(customerDb(), { data: withoutName }));
  });

  test('大きさの制限を超える予約を書けない', async () => {
    await assertSucceeds(
      createReservation(customerDb(), {
        data: reservationData({ customerName: 'あ'.repeat(100) }),
      }),
    );
    const later = addMinutes(START, 120);
    const at = { startAt: Timestamp.fromDate(later), endAt: Timestamp.fromDate(addMinutes(later, 60)) };
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({ ...at, customerName: 'あ'.repeat(101) }),
      }),
    );
    await assertFails(
      createReservation(customerDb(), {
        data: reservationData({ ...at, priceYen: '6000' }),
      }),
    );
    await assertFails(
      createReservation(customerDb(), {
        reservationId: 'a'.repeat(41),
        data: reservationData(at),
      }),
    );
  });

  test('作った予約は、アプリから更新できない（キャンセルは #10 で足す）', async () => {
    const db = customerDb();
    const reservationId = 'my-reservation';
    await assertSucceeds(createReservation(db, { reservationId }));
    await assertFails(
      updateDoc(doc(db, `${STORE_PATH}/reservations/${reservationId}`), {
        priceYen: 1,
      }),
    );
  });
});

describe('占有の記録の作成', () => {
  test('予約なしの占有の記録を作れない', async () => {
    await assertFails(
      setDoc(doc(customerDb(), slotPath(STAFF_MEMBER_ID, START)), {
        startAt: Timestamp.fromDate(START),
        reservationId: 'no-such-reservation',
      }),
    );
  });

  test('すでにある予約（同じ書き込みで作られたものではない）を指す占有の記録を作れない', async () => {
    const db = customerDb();
    const reservationId = 'existing';
    await assertSucceeds(createReservation(db, { reservationId }));
    // その予約の時間の外に、後から記録を足して時間を押さえる。
    const later = addMinutes(START, 60);
    await assertFails(
      setDoc(doc(db, slotPath(STAFF_MEMBER_ID, later)), {
        startAt: Timestamp.fromDate(later),
        reservationId,
      }),
    );
  });

  test('ID が開始時刻と合わない占有の記録を作れない', async () => {
    const db = customerDb();
    const reservationId = 'wrong-slot-id';
    const batch = writeBatch(db);
    batch.set(
      doc(db, `${STORE_PATH}/reservations/${reservationId}`),
      reservationData({}, 'kata-30'),
    );
    batch.set(
      doc(db, `${STORE_PATH}/staffMembers/${STAFF_MEMBER_ID}/slots/${slotIdOf(START)}`),
      {
        startAt: Timestamp.fromDate(addMinutes(START, 30)),
        reservationId,
      },
    );
    await assertFails(batch.commit());
  });

  test('占有の記録は更新できない', async () => {
    const db = customerDb();
    const reservationId = 'mine';
    await assertSucceeds(createReservation(db, { reservationId }));
    await assertFails(
      updateDoc(doc(db, slotPath(STAFF_MEMBER_ID, START)), {
        reservationId: 'other',
      }),
    );
  });

  test('占有の記録には、時刻と予約 ID のほかの項目を入れられない', async () => {
    const db = customerDb();
    const reservationId = 'extra-field';
    const batch = writeBatch(db);
    batch.set(
      doc(db, `${STORE_PATH}/reservations/${reservationId}`),
      reservationData({}, 'kata-30'),
    );
    batch.set(doc(db, slotPath(STAFF_MEMBER_ID, START)), {
      startAt: Timestamp.fromDate(START),
      reservationId,
      customerName: 'ゲスト-A1B2',
    });
    await assertFails(batch.commit());
  });
});

describe('予約の読み込み', () => {
  beforeEach(async () => {
    await asAdmin(async (db) => {
      await setDoc(doc(db, `${STORE_PATH}/reservations/mine`), {
        ...reservationData(),
        createdAt: Timestamp.fromDate(START),
      });
      await setDoc(doc(db, `${STORE_PATH}/reservations/others`), {
        ...reservationData({ customerUid: OTHER_CUSTOMER_UID }),
        createdAt: Timestamp.fromDate(START),
      });
    });
  });

  test('お客さんは自分の予約を読める（アプリと同じ読み方）', async () => {
    const db = customerDb();
    await assertSucceeds(getDoc(doc(db, `${STORE_PATH}/reservations/mine`)));
    // 同時 3 件の上限を確かめる読み方。
    await assertSucceeds(
      getDocs(
        query(
          collection(db, `${STORE_PATH}/reservations`),
          where('customerUid', '==', CUSTOMER_UID),
          where('status', '==', 'booked'),
          where('startAt', '>', Timestamp.fromDate(new Date('2026-11-12T09:00:00+09:00'))),
          orderBy('startAt'),
          limit(4),
        ),
      ),
    );
  });

  test('スタッフは、その店舗の予約を担当者・お客さんをまたいで読める（設定の変更にかかる予約の数え上げと同じ読み方）', async () => {
    const db = dbOf(STAFF_UID);
    await assertSucceeds(getDoc(doc(db, `${STORE_PATH}/reservations/others`)));
    await assertSucceeds(
      getDocs(
        query(
          collection(db, `${STORE_PATH}/reservations`),
          where('status', '==', 'booked'),
          where('endAt', '>', Timestamp.fromDate(new Date('2026-11-12T09:00:00+09:00'))),
          orderBy('endAt'),
        ),
      ),
    );
  });

  test('お客さんは、設定の変更にかかる予約の数え上げの読み方で、他人の予約を読めない', async () => {
    await assertFails(
      getDocs(
        query(
          collection(customerDb(), `${STORE_PATH}/reservations`),
          where('status', '==', 'booked'),
          where('endAt', '>', Timestamp.fromDate(new Date('2026-11-12T09:00:00+09:00'))),
          orderBy('endAt'),
        ),
      ),
    );
  });

  test('メンバーのドキュメントを消したアカウントは、他人の予約を読めない', async () => {
    await asAdmin((db) => deleteDoc(doc(db, `${STORE_PATH}/members/${STAFF_UID}`)));
    await assertFails(
      getDoc(doc(dbOf(STAFF_UID), `${STORE_PATH}/reservations/others`)),
    );
  });

  test('他人の予約を読めない', async () => {
    const db = customerDb();
    await assertFails(getDoc(doc(db, `${STORE_PATH}/reservations/others`)));
    await assertFails(getDocs(collection(db, `${STORE_PATH}/reservations`)));
    await assertFails(
      getDocs(
        query(
          collection(db, `${STORE_PATH}/reservations`),
          where('customerUid', '==', OTHER_CUSTOMER_UID),
        ),
      ),
    );
    await assertFails(
      getDoc(
        doc(
          testEnv.unauthenticatedContext().firestore(),
          `${STORE_PATH}/reservations/mine`,
        ),
      ),
    );
  });
});
