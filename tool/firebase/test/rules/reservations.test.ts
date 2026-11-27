import assert from 'node:assert/strict';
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

  test('作った予約の料金などは、アプリから変えられない', async () => {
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

/**
 * スタッフの予約一覧の読み方。開始時刻が START の日（日本時間）の予約を、開始時刻の順に読む
 * （reservation_repository.dart の watchReservationsOn と同じ条件）。
 */
function staffDayQuery(db: TestFirestore) {
  return query(
    collection(db, `${STORE_PATH}/reservations`),
    where('startAt', '>=', Timestamp.fromDate(new Date('2026-11-13T00:00:00+09:00'))),
    where('startAt', '<', Timestamp.fromDate(new Date('2026-11-14T00:00:00+09:00'))),
    orderBy('startAt'),
  );
}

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
      // 他人の、お客さんがキャンセルした予約（スタッフの予約一覧に残して出す、要件 41）。
      await setDoc(doc(db, `${STORE_PATH}/reservations/others-cancelled`), {
        ...reservationData({
          customerUid: OTHER_CUSTOMER_UID,
          startAt: Timestamp.fromDate(new Date('2026-11-13T15:00:00+09:00')),
          endAt: Timestamp.fromDate(new Date('2026-11-13T16:00:00+09:00')),
          status: 'cancelled',
          cancelledAt: Timestamp.fromDate(START),
          cancelledBy: 'customer',
        }),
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

  test('スタッフは、その店舗の予約を日付で（担当者・お客さんをまたいで、キャンセル済みも含めて）読める（スタッフの予約一覧と同じ読み方）', async () => {
    const snapshot = await assertSucceeds(
      getDocs(staffDayQuery(dbOf(STAFF_UID))),
    );
    assert.deepEqual(snapshot.docs.map((d) => d.id).sort(), [
      'mine',
      'others',
      'others-cancelled',
    ]);
  });

  test('お客さんは、スタッフの予約一覧の読み方（日付のクエリ）で、他人の予約を読めない', async () => {
    await assertFails(getDocs(staffDayQuery(customerDb())));
  });

  test('メンバーのドキュメントを消したアカウントは、日付のクエリで予約を読めない', async () => {
    await asAdmin((db) => deleteDoc(doc(db, `${STORE_PATH}/members/${STAFF_UID}`)));
    await assertFails(getDocs(staffDayQuery(dbOf(STAFF_UID))));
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

  test('お客さんは、予約一覧の読み方（自分の予約をすべて）で読める', async () => {
    await assertSucceeds(
      getDocs(
        query(
          collection(customerDb(), `${STORE_PATH}/reservations`),
          where('customerUid', '==', CUSTOMER_UID),
        ),
      ),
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

// ---- キャンセル（技術的な決定 4・6・51） ----
// ルールは request.time（エミュレータでは実際の時刻）で判定するので、予約の日時は
// テストを動かした時刻から決める。

const HOUR = 60 * 60 * 1000;
const JST_OFFSET = 9 * HOUR;

/** 日本時間で今日から [days] 日後の [hour]:[minute] の時刻。 */
function jstAt(days: number, hour: number, minute = 0): Date {
  const jstNow = new Date(Date.now() + JST_OFFSET);
  return new Date(
    Date.UTC(
      jstNow.getUTCFullYear(),
      jstNow.getUTCMonth(),
      jstNow.getUTCDate() + days,
      hour,
      minute,
    ) - JST_OFFSET,
  );
}

/** 30 分の区切りに切り捨てた時刻。 */
const floorToSlot = (date: Date) =>
  new Date(Math.floor(date.getTime() / (30 * 60 * 1000)) * 30 * 60 * 1000);

/** 開発者用のスクリプトと同じく、ルールを通さずに予約本体と占有の記録を入れる。 */
async function seedReservation(
  reservationId: string,
  start: Date,
  {
    customerUid = CUSTOMER_UID,
    menuId = 'zenshin-60',
    status = 'booked',
    slotStaffMemberId = STAFF_MEMBER_ID,
  }: {
    customerUid?: string;
    menuId?: MenuId;
    status?: string;
    slotStaffMemberId?: string;
  } = {},
): Promise<void> {
  const menu = MENUS[menuId];
  await asAdmin(async (db) => {
    await setDoc(doc(db, `${STORE_PATH}/reservations/${reservationId}`), {
      ...reservationData(
        {
          customerUid,
          startAt: Timestamp.fromDate(start),
          endAt: Timestamp.fromDate(addMinutes(start, menu.durationMinutes)),
          status,
          createdAt: Timestamp.fromDate(addMinutes(start, -24 * 60)),
        },
        menuId,
      ),
      ...(status === 'cancelled'
        ? { cancelledAt: Timestamp.now(), cancelledBy: 'customer' }
        : {}),
    });
    if (status !== 'booked') return;
    for (const slotStart of slotStarts(start, menu.durationMinutes)) {
      await setDoc(doc(db, slotPath(slotStaffMemberId, slotStart)), {
        startAt: Timestamp.fromDate(slotStart),
        reservationId,
      });
    }
  });
}

/**
 * アプリ（ReservationRepository.cancelReservation）と同じキャンセル。
 * 1 回のトランザクションで予約と占有の記録を読み、予約をキャンセル済みにして、
 * この予約を指す占有の記録を消す。
 */
function cancelReservation(
  db: TestFirestore,
  reservationId: string,
  {
    cancelledBy,
    extra = {},
    slotStaffMemberId,
  }: {
    cancelledBy: string;
    extra?: Record<string, unknown>;
    slotStaffMemberId?: string;
  },
): Promise<void> {
  return runTransaction(db, async (transaction) => {
    const reservationRef = doc(db, `${STORE_PATH}/reservations/${reservationId}`);
    const reservation = (await transaction.get(reservationRef)).data()!;
    const start = (reservation.startAt as Timestamp).toDate();
    const slotRefs = slotStarts(start, reservation.durationMinutes as number).map(
      (slotStart) =>
        doc(
          db,
          slotPath(
            slotStaffMemberId ?? (reservation.staffMemberId as string),
            slotStart,
          ),
        ),
    );
    const slots = [];
    for (const slotRef of slotRefs) slots.push(await transaction.get(slotRef));
    transaction.update(reservationRef, {
      status: 'cancelled',
      cancelledAt: serverTimestamp(),
      cancelledBy,
      ...extra,
    });
    for (const slot of slots) {
      if (slot.data()?.reservationId === reservationId) {
        transaction.delete(slot.ref);
      }
    }
  });
}

/**
 * 予約を読まずに、予約の update だけを書く。予約を読めない人（他人・スタッフでなくなった
 * アカウント）のキャンセルを、読み込みのルールや占有の記録の delete のルールではなく、
 * 予約の update のルールで確かめるために使う。
 */
function cancelOnlyReservation(
  db: TestFirestore,
  reservationId: string,
  cancelledBy: string,
): Promise<void> {
  return updateDoc(doc(db, `${STORE_PATH}/reservations/${reservationId}`), {
    status: 'cancelled',
    cancelledAt: serverTimestamp(),
    cancelledBy,
  });
}

/** ルールを通さずに読んだ、予約の状態と、残っている占有の記録の数。 */
async function stateOf(
  reservationId: string,
  start: Date,
  minutes: number,
): Promise<{ status: unknown; cancelledBy: unknown; slots: number }> {
  let result = { status: undefined as unknown, cancelledBy: undefined as unknown, slots: 0 };
  await asAdmin(async (db) => {
    const reservation = (
      await getDoc(doc(db, `${STORE_PATH}/reservations/${reservationId}`))
    ).data();
    let slots = 0;
    for (const slotStart of slotStarts(start, minutes)) {
      if ((await getDoc(doc(db, slotPath(STAFF_MEMBER_ID, slotStart)))).exists()) {
        slots++;
      }
    }
    result = {
      status: reservation?.status,
      cancelledBy: reservation?.cancelledBy,
      slots,
    };
  });
  return result;
}

describe('予約のキャンセル', () => {
  // 前日までにキャンセルできる、2 日後の 10:00 の予約。
  const twoDaysLater = () => jstAt(2, 10);

  test('お客さんは、前日までなら自分の予約をキャンセルでき、占有の記録も同じ書き込みで消える（120 分でもルールの読み込みの上限を超えない）', async () => {
    const start = twoDaysLater();
    await seedReservation('mine', start, { menuId: 'long-120' });

    await assertSucceeds(
      cancelReservation(customerDb(), 'mine', { cancelledBy: 'customer' }),
    );

    assert.deepEqual(await stateOf('mine', start, 120), {
      status: 'cancelled',
      cancelledBy: 'customer',
      slots: 0,
    });
  });

  test('スタッフは、開始時刻の前なら、その店舗の予約をキャンセルできる（120 分でもルールの読み込みの上限を超えない）', async () => {
    const start = twoDaysLater();
    await seedReservation('customers', start, { menuId: 'long-120' });

    await assertSucceeds(
      cancelReservation(dbOf(STAFF_UID), 'customers', { cancelledBy: 'staff' }),
    );

    assert.deepEqual(await stateOf('customers', start, 120), {
      status: 'cancelled',
      cancelledBy: 'staff',
      slots: 0,
    });
  });

  test('お客さんは、明日の予約を今日キャンセルできる（期限は、開始の 24 時間前ではなく予約日の 0:00）', async () => {
    // 明日の 0:00 ちょうどの予約。期限（予約日の 0:00）は開始時刻と同じで、
    // 開始の 24 時間前（今日の 0:00）はもう過ぎている。
    await seedReservation('tomorrow', jstAt(1, 0));

    await assertSucceeds(
      cancelReservation(customerDb(), 'tomorrow', { cancelledBy: 'customer' }),
    );
  });

  test('スタッフは、当日のこれからの予約をキャンセルできる（期限は、予約日の 0:00 ではなく開始時刻）', async () => {
    // 数分後の予約。日本時間の 23:55 より後に動かすと翌日の予約になり、当日の
    // 確かめにならない（それでも、開始時刻より前なので成功する）。
    const start = new Date(Math.ceil((Date.now() + 5 * 60 * 1000) / 1000) * 1000);
    await seedReservation('soon', start);

    await assertSucceeds(
      cancelReservation(dbOf(STAFF_UID), 'soon', { cancelledBy: 'staff' }),
    );
  });

  test('お客さんが当日に自分の予約をキャンセルできない', async () => {
    // 日本時間の今日 23:30 の予約（予約日の 0:00 を過ぎている）。
    await seedReservation('today', jstAt(0, 23, 30));

    await assertFails(
      cancelReservation(customerDb(), 'today', { cancelledBy: 'customer' }),
    );
  });

  describe('キャンセル受付期限の設定（#112 要件 12・13、技術的な決定 2、テスト方針 3）', () => {
    const RULES_PATH = `${STORE_PATH}/settings/bookingRules`;
    const OPTIONS = [12, 15, 18, 21, 24] as const;

    /** キャンセル受付期限を [hour] 時にした設定を、ルールを通さずに書く。 */
    const setDeadlineHour = (hour: unknown) =>
      asAdmin((db) =>
        setDoc(doc(db, RULES_PATH), {
          slotIntervalMinutes: 30,
          bookingDaysAhead: 30,
          sameDayCutoffHours: null,
          customerCancelDeadlineHour: hour,
        }),
      );

    /** 日本時間の今日の 0:00 からの経過（分）。 */
    const jstMinutesNow = () => {
      const jstNow = new Date(Date.now() + JST_OFFSET);
      return jstNow.getUTCHours() * 60 + jstNow.getUTCMinutes();
    };

    // ルールは本物の現在時刻（request.time）で期限を確かめ、テストから時刻を決められない。
    // そこで、明日の予約（期限は今日の設定の時刻）を使い、今の時刻から、期限の前になる
    // 設定と、期限を過ぎている設定を選ぶ。境目のすぐ近く（5 分以内）の設定は使わない。

    test('お客さんは、設定の時刻より前なら、明日の予約をキャンセルできる', async (t) => {
      const now = jstMinutesNow();
      const hour = OPTIONS.find((h) => h * 60 > now + 5);
      if (hour === undefined) {
        t.skip('日本時間の 23:55 より後は、期限の前になる設定がない');
        return;
      }
      await setDeadlineHour(hour);
      await seedReservation('tomorrow', jstAt(1, 10));

      await assertSucceeds(
        cancelReservation(customerDb(), 'tomorrow', { cancelledBy: 'customer' }),
      );
    });

    test('お客さんは、設定の時刻を過ぎたら、明日の予約もキャンセルできない（設定がなければ前日 24 時なのでできる）', async (t) => {
      const now = jstMinutesNow();
      const passed = OPTIONS.filter((h) => h < 24 && h * 60 + 5 < now);
      const hour = passed.at(-1);
      if (hour === undefined) {
        // 期限を過ぎた設定は、日本時間の 12:05 より後にだけ作れる（12 時がいちばん早い選択肢）。
        t.skip('日本時間の 12:05 より前は、明日の予約で期限を過ぎた設定を作れない');
        return;
      }
      await setDeadlineHour(hour);
      await seedReservation('tomorrow', jstAt(1, 10));

      await assertFails(
        cancelReservation(customerDb(), 'tomorrow', { cancelledBy: 'customer' }),
      );

      // 同じ予約でも、設定のドキュメントがなければ前日 24 時なので、キャンセルできる。
      await asAdmin((db) => deleteDoc(doc(db, RULES_PATH)));
      await assertSucceeds(
        cancelReservation(customerDb(), 'tomorrow', { cancelledBy: 'customer' }),
      );
    });

    test('設定がないときは前日 24 時: 明日の予約はでき、今日の予約はできない', async () => {
      await seedReservation('tomorrow', jstAt(1, 0));
      await seedReservation('today', jstAt(0, 23, 30));

      await assertSucceeds(
        cancelReservation(customerDb(), 'tomorrow', { cancelledBy: 'customer' }),
      );
      await assertFails(
        cancelReservation(customerDb(), 'today', { cancelledBy: 'customer' }),
      );
    });

    test('設定の値が選択肢の外（ルールを通さずに書かれたもの）なら、前日 24 時として扱う', async () => {
      await setDeadlineHour('broken');
      await seedReservation('tomorrow', jstAt(1, 0));

      await assertSucceeds(
        cancelReservation(customerDb(), 'tomorrow', { cancelledBy: 'customer' }),
      );
    });

    test('設定があっても、120 分の予約のキャンセルがルールの読み込みの上限を超えない', async () => {
      await setDeadlineHour(12);
      const start = jstAt(2, 10);
      await seedReservation('long', start, { menuId: 'long-120' });

      await assertSucceeds(
        cancelReservation(customerDb(), 'long', { cancelledBy: 'customer' }),
      );
      assert.deepEqual(await stateOf('long', start, 120), {
        status: 'cancelled',
        cancelledBy: 'customer',
        slots: 0,
      });
    });

    test('スタッフのキャンセルは設定によらず、開始時刻の前ならできる', async () => {
      await setDeadlineHour(12);
      // 数分後の予約（お客さんの期限はとうに過ぎている）。
      const start = new Date(Math.ceil((Date.now() + 5 * 60 * 1000) / 1000) * 1000);
      await seedReservation('soon', start);

      await assertSucceeds(
        cancelReservation(dbOf(STAFF_UID), 'soon', { cancelledBy: 'staff' }),
      );
    });
  });

  test('スタッフが開始時刻を過ぎた予約をキャンセルできない', async () => {
    await seedReservation('started', floorToSlot(new Date(Date.now() - HOUR)));

    await assertFails(
      cancelReservation(dbOf(STAFF_UID), 'started', { cancelledBy: 'staff' }),
    );
  });

  test('キャンセル済みを予約済みに戻せない（キャンセル済みをもう一度キャンセルすることもできない）', async () => {
    await seedReservation('cancelled', twoDaysLater(), { status: 'cancelled' });
    const ref = (db: TestFirestore) =>
      doc(db, `${STORE_PATH}/reservations/cancelled`);

    for (const db of [customerDb(), dbOf(STAFF_UID)]) {
      await assertFails(updateDoc(ref(db), { status: 'booked' }));
    }
    await assertFails(
      updateDoc(ref(customerDb()), {
        status: 'cancelled',
        cancelledAt: serverTimestamp(),
        cancelledBy: 'customer',
      }),
    );
  });

  test('cancelledBy を役割と違う値にできない', async () => {
    await seedReservation('mine', twoDaysLater());

    await assertFails(
      cancelReservation(customerDb(), 'mine', { cancelledBy: 'staff' }),
    );
    await assertFails(
      cancelReservation(customerDb(), 'mine', { cancelledBy: 'someone' }),
    );
    await assertFails(
      cancelReservation(dbOf(STAFF_UID), 'mine', { cancelledBy: 'customer' }),
    );
  });

  test('予約の更新で、status・cancelledAt・cancelledBy 以外の項目を変えられない', async () => {
    await seedReservation('mine', twoDaysLater());

    for (const extra of [
      { priceYen: 1 },
      { startAt: Timestamp.fromDate(jstAt(3, 10)) },
      { customerUid: OTHER_CUSTOMER_UID },
      { note: '余分な項目' },
      // キャンセルした日時は、サーバーの時刻だけ。
      { cancelledAt: Timestamp.fromDate(new Date('2026-01-01T00:00:00+09:00')) },
    ]) {
      await assertFails(
        cancelReservation(customerDb(), 'mine', { cancelledBy: 'customer', extra }),
      );
    }
    // 状態を変えずに、キャンセルの項目だけを書く。
    await assertFails(
      updateDoc(doc(customerDb(), `${STORE_PATH}/reservations/mine`), {
        cancelledAt: serverTimestamp(),
        cancelledBy: 'customer',
      }),
    );
    // キャンセルの項目を書かずに、状態だけを変える。
    await assertFails(
      updateDoc(doc(customerDb(), `${STORE_PATH}/reservations/mine`), {
        status: 'cancelled',
      }),
    );
    // どれも書かれていない。
    assert.equal((await stateOf('mine', twoDaysLater(), 60)).status, 'booked');
  });

  test('他人の予約をキャンセルできない', async () => {
    const start = twoDaysLater();
    await seedReservation('mine', start);

    // 他人は予約を読めないので、読まずに予約の update だけを書く（update のルールで
    // 拒否されることを確かめる）。
    await assertFails(
      cancelOnlyReservation(dbOf(OTHER_CUSTOMER_UID), 'mine', 'customer'),
    );
    // 同じ書き方で、持ち主ならキャンセルできる。
    await assertSucceeds(cancelOnlyReservation(customerDb(), 'mine', 'customer'));
  });

  test('他人の予約の占有の記録を削除できない', async () => {
    const mine = twoDaysLater();
    await seedReservation('mine', mine);
    const others = jstAt(2, 14);
    await seedReservation('others', others, { customerUid: OTHER_CUSTOMER_UID });
    const otherDb = dbOf(OTHER_CUSTOMER_UID);

    // 他人の予約の記録だけを消す。
    await assertFails(deleteDoc(doc(otherDb, slotPath(STAFF_MEMBER_ID, mine))));
    // 自分の予約のキャンセルと同じ書き込みで、他人の予約の記録を消す。
    await assertFails(
      runTransaction(otherDb, async (transaction) => {
        transaction.update(doc(otherDb, `${STORE_PATH}/reservations/others`), {
          status: 'cancelled',
          cancelledAt: serverTimestamp(),
          cancelledBy: 'customer',
        });
        for (const start of slotStarts(others, 60)) {
          transaction.delete(doc(otherDb, slotPath(STAFF_MEMBER_ID, start)));
        }
        transaction.delete(doc(otherDb, slotPath(STAFF_MEMBER_ID, mine)));
      }),
    );
    assert.equal((await stateOf('mine', mine, 60)).slots, 2);
  });

  test('予約をキャンセルせずに、占有の記録だけを消せない（自分の予約やスタッフでも）', async () => {
    const start = twoDaysLater();
    await seedReservation('mine', start);

    for (const db of [customerDb(), dbOf(STAFF_UID)]) {
      await assertFails(deleteDoc(doc(db, slotPath(STAFF_MEMBER_ID, start))));
    }
  });

  test('予約の担当者と違う担当者の下の占有の記録は、キャンセルで消せない', async () => {
    // 予約の担当者は院長だが、記録が別の担当者の下にある（ルールを通さずに作ったもの）。
    await seedReservation('mine', twoDaysLater(), { slotStaffMemberId: 'kyushoku' });

    await assertFails(
      cancelReservation(customerDb(), 'mine', {
        cancelledBy: 'customer',
        slotStaffMemberId: 'kyushoku',
      }),
    );
  });

  test('メンバーのドキュメントを消したアカウントは、スタッフとしてキャンセルできない', async () => {
    const start = twoDaysLater();
    await seedReservation('customers', start);
    await asAdmin((db) => deleteDoc(doc(db, `${STORE_PATH}/members/${STAFF_UID}`)));

    // スタッフでなくなったアカウントは予約を読めないので、読まずに予約の update だけを書く。
    await assertFails(cancelOnlyReservation(dbOf(STAFF_UID), 'customers', 'staff'));
    // 同じ書き方で、メンバーのドキュメントを戻せばキャンセルできる。
    await asAdmin((db) =>
      setDoc(doc(db, `${STORE_PATH}/members/${STAFF_UID}`), { role: 'staff' }),
    );
    await assertSucceeds(cancelOnlyReservation(dbOf(STAFF_UID), 'customers', 'staff'));
  });
});
