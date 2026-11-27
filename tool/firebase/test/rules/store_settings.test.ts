// 営業時間と休業日の書き込みのルール（#13。技術的な決定 6・8、テスト方針 6）、
// 予約の決まりの設定のルール（#112 技術的な決定 1・2、テスト方針 3）と、
// ログインしていない人の読み取り（#87 要件 25、テスト方針 7）。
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
  deleteField,
  doc,
  getDoc,
  getDocs,
  query,
  runTransaction,
  setDoc,
  setLogLevel,
  updateDoc,
  where,
} from 'firebase/firestore';

import { JST_OFFSET_MINUTES, STORE_ID } from '../../src/constants.ts';
import { BOOKING_RULES, BUSINESS_HOURS } from '../../src/seed_data.ts';
import { TEST_PROJECT_ID } from '../../test_support/emulator_project.ts';

const STAFF_UID = 'staff-uid';
const CUSTOMER_UID = 'customer-uid';
const STORE_PATH = `stores/${STORE_ID}`;
const HOURS_PATH = `${STORE_PATH}/settings/businessHours`;
const RULES_PATH = `${STORE_PATH}/settings/bookingRules`;

/**
 * 日本時間の今日から [days] 日後の日付（yyyy-MM-dd）。ルールは本物の現在時刻
 * （request.time）で過去の日付を判定するので、テストの日付も今日から求める。
 */
function jstDate(days: number, { hoursAgo = 0 } = {}): string {
  const jstNow = new Date(
    Date.now() + (JST_OFFSET_MINUTES - hoursAgo * 60) * 60 * 1000,
  );
  jstNow.setUTCDate(jstNow.getUTCDate() + days);
  return jstNow.toISOString().slice(0, 10);
}

const closedDayPath = (date: string) => `${STORE_PATH}/dateOverrides/${date}`;
const closedDay = (date: string) => ({ date, isClosed: true });

const CLOSED_DAY = jstDate(7);
const CLOSED_DAY_PATH = closedDayPath(CLOSED_DAY);
const VALID_CLOSED_DAY = closedDay(CLOSED_DAY);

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
  });
});

function asAdmin(
  callback: (db: TestFirestore) => Promise<unknown>,
): Promise<void> {
  return testEnv.withSecurityRulesDisabled(async (context) => {
    await callback(context.firestore());
  });
}

const staffDb = () => testEnv.authenticatedContext(STAFF_UID).firestore();
const customerDb = () => testEnv.authenticatedContext(CUSTOMER_UID).firestore();
const signedOutDb = () => testEnv.unauthenticatedContext().firestore();

/** 営業時間の 1 つの曜日だけを [day] に替えたもの。 */
function hoursWith(weekday: keyof typeof BUSINESS_HOURS, day: unknown) {
  return { ...BUSINESS_HOURS, [weekday]: day };
}

describe('ログインしていない人の読み取り（#87 要件 25）', () => {
  beforeEach(async () => {
    await asAdmin(async (db) => {
      await setDoc(doc(db, HOURS_PATH), BUSINESS_HOURS);
      await setDoc(doc(db, CLOSED_DAY_PATH), VALID_CLOSED_DAY);
    });
  });

  test('ログインしていない人は、営業時間（settings/businessHours）を get できる', async () => {
    await assertSucceeds(getDoc(doc(signedOutDb(), HOURS_PATH)));
  });

  test('ログインしていない人は、休業日（dateOverrides）を、アプリと同じ範囲の問い合わせで read できる', async () => {
    const db = signedOutDb();
    await assertSucceeds(
      getDocs(
        query(
          collection(db, `${STORE_PATH}/dateOverrides`),
          where('date', '>=', jstDate(0)),
          where('date', '<=', jstDate(30)),
        ),
      ),
    );
    await assertSucceeds(getDoc(doc(db, CLOSED_DAY_PATH)));
  });

  test('ログインしていない人は、営業時間も休業日も書けない（作成・変更・削除）', async () => {
    const db = signedOutDb();
    await assertFails(setDoc(doc(db, HOURS_PATH), BUSINESS_HOURS));
    await assertFails(
      updateDoc(doc(db, HOURS_PATH), {
        monday: { isOpen: true, openTime: '10:00', closeTime: '19:00' },
      }),
    );
    await assertFails(deleteDoc(doc(db, HOURS_PATH)));
    await assertFails(
      setDoc(doc(db, closedDayPath(jstDate(8))), closedDay(jstDate(8))),
    );
    await assertFails(setDoc(doc(db, CLOSED_DAY_PATH), VALID_CLOSED_DAY));
    await assertFails(deleteDoc(doc(db, CLOSED_DAY_PATH)));
  });

  test('ログインしていない人は、営業時間のほかの設定と店舗のドキュメントは読めない', async () => {
    await asAdmin((db) =>
      setDoc(doc(db, `${STORE_PATH}/settings/other`), { any: 'data' }),
    );
    const db = signedOutDb();
    await assertFails(getDoc(doc(db, `${STORE_PATH}/settings/other`)));
    await assertFails(getDocs(collection(db, `${STORE_PATH}/settings`)));
    await assertFails(getDoc(doc(db, STORE_PATH)));
  });
});

describe('営業時間（settings/businessHours）', () => {
  test('スタッフは、アプリと同じ形（月〜日のすべて）でトランザクションで保存できる', async () => {
    const db = staffDb();
    await assertSucceeds(
      runTransaction(db, async (transaction) => {
        transaction.set(doc(db, HOURS_PATH), BUSINESS_HOURS);
      }),
    );
    // 2 回目（ドキュメントがある状態での上書き）も保存できる。
    await assertSucceeds(
      runTransaction(db, async (transaction) => {
        transaction.set(
          doc(db, HOURS_PATH),
          hoursWith('monday', {
            isOpen: true,
            openTime: '09:30',
            closeTime: '23:30',
          }),
        );
      }),
    );
  });

  test('お客さんとログインしていない人は、営業時間を書けない', async () => {
    await assertFails(setDoc(doc(customerDb(), HOURS_PATH), BUSINESS_HOURS));
    await assertFails(setDoc(doc(signedOutDb(), HOURS_PATH), BUSINESS_HOURS));

    await asAdmin((db) => setDoc(doc(db, HOURS_PATH), BUSINESS_HOURS));
    await assertFails(
      updateDoc(doc(customerDb(), HOURS_PATH), {
        monday: { isOpen: true, openTime: '10:00', closeTime: '19:00' },
      }),
    );
  });

  test('メンバーのドキュメントを消すと、次の操作からスタッフとして書けなくなる', async () => {
    const db = staffDb();
    await assertSucceeds(setDoc(doc(db, HOURS_PATH), BUSINESS_HOURS));

    await asAdmin((adminDb) =>
      deleteDoc(doc(adminDb, `${STORE_PATH}/members/${STAFF_UID}`)),
    );

    await assertFails(setDoc(doc(db, HOURS_PATH), BUSINESS_HOURS));
  });

  test('スタッフでも、営業時間を削除できない', async () => {
    await asAdmin((db) => setDoc(doc(db, HOURS_PATH), BUSINESS_HOURS));
    await assertFails(deleteDoc(doc(staffDb(), HOURS_PATH)));
  });

  test('30 分単位でない時刻（"10:15" など）や、形の違う時刻を書けない', async () => {
    const db = staffDb();
    for (const time of ['10:15', '10:45', '9:00', '24:00', '10:00:00', 1000]) {
      await assertFails(
        setDoc(
          doc(db, HOURS_PATH),
          hoursWith('tuesday', {
            isOpen: true,
            openTime: time,
            closeTime: '19:00',
          }),
        ),
      );
      await assertFails(
        setDoc(
          doc(db, HOURS_PATH),
          hoursWith('tuesday', {
            isOpen: true,
            openTime: '10:00',
            closeTime: time,
          }),
        ),
      );
    }
  });

  test('定休日の時刻は "HH:mm" の形だけを確かめ、30 分単位でなくても書ける（アプリと同じ条件）', async () => {
    const db = staffDb();
    await assertSucceeds(
      setDoc(
        doc(db, HOURS_PATH),
        hoursWith('monday', {
          isOpen: false,
          openTime: '10:15',
          closeTime: '18:45',
        }),
      ),
    );
    for (const time of ['9:00', '24:00', '10:00:00', 1000]) {
      await assertFails(
        setDoc(
          doc(db, HOURS_PATH),
          hoursWith('monday', {
            isOpen: false,
            openTime: time,
            closeTime: '19:00',
          }),
        ),
      );
    }
  });

  test('営業する日は、終了時刻が開始時刻と同じか前なら書けない。定休日なら書ける', async () => {
    const db = staffDb();
    await assertFails(
      setDoc(
        doc(db, HOURS_PATH),
        hoursWith('tuesday', {
          isOpen: true,
          openTime: '10:00',
          closeTime: '10:00',
        }),
      ),
    );
    await assertFails(
      setDoc(
        doc(db, HOURS_PATH),
        hoursWith('tuesday', {
          isOpen: true,
          openTime: '10:00',
          closeTime: '09:30',
        }),
      ),
    );
    await assertSucceeds(
      setDoc(
        doc(db, HOURS_PATH),
        hoursWith('tuesday', {
          isOpen: false,
          openTime: '10:00',
          closeTime: '09:30',
        }),
      ),
    );
  });

  test('曜日が欠けたもの・決められた項目以外を含むものは書けない', async () => {
    const db = staffDb();
    const { sunday: _, ...withoutSunday } = BUSINESS_HOURS;
    await assertFails(setDoc(doc(db, HOURS_PATH), withoutSunday));
    await assertFails(
      setDoc(doc(db, HOURS_PATH), { ...BUSINESS_HOURS, holiday: 'x' }),
    );
    await assertFails(
      setDoc(
        doc(db, HOURS_PATH),
        hoursWith('monday', { ...BUSINESS_HOURS.monday, note: 'x' }),
      ),
    );
    await assertFails(
      setDoc(
        doc(db, HOURS_PATH),
        hoursWith('monday', { isOpen: false, openTime: '10:00' }),
      ),
    );

    await asAdmin((adminDb) =>
      setDoc(doc(adminDb, HOURS_PATH), BUSINESS_HOURS),
    );
    await assertFails(
      updateDoc(doc(db, HOURS_PATH), { sunday: deleteField() }),
    );
  });

  test('型の違う値を書けない', async () => {
    const db = staffDb();
    await assertFails(
      setDoc(
        doc(db, HOURS_PATH),
        hoursWith('monday', {
          isOpen: 'false',
          openTime: '10:00',
          closeTime: '19:00',
        }),
      ),
    );
    await assertFails(setDoc(doc(db, HOURS_PATH), hoursWith('monday', true)));
  });
});

describe('休業日（dateOverrides）', () => {
  test('スタッフは、アプリと同じ形でトランザクションで追加・削除できる', async () => {
    const db = staffDb();
    await assertSucceeds(
      runTransaction(db, async (transaction) => {
        transaction.set(doc(db, CLOSED_DAY_PATH), VALID_CLOSED_DAY);
      }),
    );
    // すでにある休業日を、もう一度追加しても成功する。
    await assertSucceeds(
      runTransaction(db, async (transaction) => {
        transaction.set(doc(db, CLOSED_DAY_PATH), VALID_CLOSED_DAY);
      }),
    );
    await assertSucceeds(
      runTransaction(db, async (transaction) => {
        transaction.delete(doc(db, CLOSED_DAY_PATH));
      }),
    );
  });

  test('お客さんとログインしていない人は、休業日を追加・削除できない', async () => {
    await assertFails(
      setDoc(doc(customerDb(), CLOSED_DAY_PATH), VALID_CLOSED_DAY),
    );
    await assertFails(
      setDoc(doc(signedOutDb(), CLOSED_DAY_PATH), VALID_CLOSED_DAY),
    );

    await asAdmin((db) => setDoc(doc(db, CLOSED_DAY_PATH), VALID_CLOSED_DAY));
    await assertFails(deleteDoc(doc(customerDb(), CLOSED_DAY_PATH)));
    await assertFails(deleteDoc(doc(signedOutDb(), CLOSED_DAY_PATH)));
  });

  test('date が ID と違う、または isClosed が true でないものは書けない', async () => {
    const db = staffDb();
    await assertFails(
      setDoc(doc(db, CLOSED_DAY_PATH), { date: jstDate(8), isClosed: true }),
    );
    await assertFails(
      setDoc(doc(db, CLOSED_DAY_PATH), { date: CLOSED_DAY, isClosed: false }),
    );
    await assertFails(
      setDoc(doc(db, CLOSED_DAY_PATH), { date: CLOSED_DAY, isClosed: 'true' }),
    );
  });

  test('決められた項目以外を含むもの・項目が欠けたものは書けない', async () => {
    const db = staffDb();
    await assertFails(
      setDoc(doc(db, CLOSED_DAY_PATH), {
        ...VALID_CLOSED_DAY,
        openTime: '10:00',
      }),
    );
    await assertFails(setDoc(doc(db, CLOSED_DAY_PATH), { date: CLOSED_DAY }));
  });

  test('日本時間の今日は追加できる。過去の日付は追加できない（今日は 1 時間前の時刻の日付で決める）', async () => {
    const db = staffDb();
    // ルールの「今日」は、1 時間前の時刻の日付（0:00〜1:00 は前日）。
    const ruleToday = jstDate(0, { hoursAgo: 1 });
    const ruleYesterday = jstDate(-1, { hoursAgo: 1 });
    await assertSucceeds(
      setDoc(doc(db, closedDayPath(jstDate(0))), closedDay(jstDate(0))),
    );
    await assertSucceeds(
      setDoc(doc(db, closedDayPath(ruleToday)), closedDay(ruleToday)),
    );
    await assertFails(
      setDoc(doc(db, closedDayPath(ruleYesterday)), closedDay(ruleYesterday)),
    );
    await assertFails(
      setDoc(doc(db, closedDayPath(jstDate(-2))), closedDay(jstDate(-2))),
    );
  });

  test('「今日」の余裕は 1 時間だけで、昨日は日本時間の 1:00 を過ぎると追加できない', async () => {
    // 日本時間の 1:00 より後に実行したときだけ確かめられる（0:00〜1:00 は余裕の内側なので通る）。
    const jstHour = new Date(
      Date.now() + JST_OFFSET_MINUTES * 60 * 1000,
    ).getUTCHours();
    if (jstHour < 1) return;
    await assertFails(
      setDoc(
        doc(staffDb(), closedDayPath(jstDate(-1))),
        closedDay(jstDate(-1)),
      ),
    );
  });

  test('過ぎた休業日も、スタッフは削除できる', async () => {
    const yesterday = jstDate(-1);
    await asAdmin((db) =>
      setDoc(doc(db, closedDayPath(yesterday)), closedDay(yesterday)),
    );
    await assertSucceeds(deleteDoc(doc(staffDb(), closedDayPath(yesterday))));
  });

  test('ID が存在する日付の yyyy-MM-dd の形でなければ書けない', async () => {
    const db = staffDb();
    const nextYear = Number(jstDate(0).slice(0, 4)) + 1;
    for (const id of [
      `${nextYear}-11-5`,
      `${nextYear}-13-01`,
      `${nextYear}-11-32`,
      `${nextYear}-02-31`,
      `${nextYear}-04-31`,
      `${nextYear}-00-10`,
      'tomorrow',
    ]) {
      await assertFails(
        setDoc(doc(db, `${STORE_PATH}/dateOverrides/${id}`), {
          date: id,
          isClosed: true,
        }),
      );
    }
  });
});

describe('予約の決まりの設定（settings/bookingRules、#112）', () => {
  test('ログインしている人（お客さん・スタッフ）は読め、ログインしていない人は読めない', async () => {
    await asAdmin((db) => setDoc(doc(db, RULES_PATH), BOOKING_RULES));

    await assertSucceeds(getDoc(doc(customerDb(), RULES_PATH)));
    await assertSucceeds(getDoc(doc(staffDb(), RULES_PATH)));
    await assertFails(getDoc(doc(signedOutDb(), RULES_PATH)));
  });

  test('ドキュメントがなくても、ログインしている人は読める（既定の値として読む）', async () => {
    await assertSucceeds(getDoc(doc(customerDb(), RULES_PATH)));
  });

  test('スタッフは、選択肢の値で 4 つのフィールドをまとめて書ける（アプリと同じトランザクション）', async () => {
    const db = staffDb();
    for (const customerCancelDeadlineHour of [12, 15, 18, 21, 24]) {
      await assertSucceeds(
        runTransaction(db, async (transaction) => {
          transaction.set(doc(db, RULES_PATH), {
            ...BOOKING_RULES,
            customerCancelDeadlineHour,
          });
        }),
      );
    }
    await assertSucceeds(
      setDoc(doc(db, RULES_PATH), {
        slotIntervalMinutes: 60,
        bookingDaysAhead: 90,
        sameDayCutoffHours: 6,
        customerCancelDeadlineHour: 12,
      }),
    );
  });

  test('お客さんとログインしていない人は書けない（作成・変更・削除）', async () => {
    for (const db of [customerDb(), signedOutDb()]) {
      await assertFails(setDoc(doc(db, RULES_PATH), BOOKING_RULES));
    }
    await asAdmin((db) => setDoc(doc(db, RULES_PATH), BOOKING_RULES));
    for (const db of [customerDb(), signedOutDb()]) {
      await assertFails(
        updateDoc(doc(db, RULES_PATH), { customerCancelDeadlineHour: 12 }),
      );
      await assertFails(deleteDoc(doc(db, RULES_PATH)));
    }
  });

  test('スタッフも削除はできない', async () => {
    await asAdmin((db) => setDoc(doc(db, RULES_PATH), BOOKING_RULES));
    await assertFails(deleteDoc(doc(staffDb(), RULES_PATH)));
  });

  test('選択肢の外の値・型の違う値は書けない', async () => {
    const db = staffDb();
    for (const [field, value] of [
      ['slotIntervalMinutes', 15],
      ['slotIntervalMinutes', '30'],
      ['bookingDaysAhead', 31],
      ['bookingDaysAhead', 30.5],
      ['sameDayCutoffHours', 4],
      ['sameDayCutoffHours', 0],
      ['sameDayCutoffHours', '1'],
      ['customerCancelDeadlineHour', 13],
      ['customerCancelDeadlineHour', 0],
      ['customerCancelDeadlineHour', 23.5],
      ['customerCancelDeadlineHour', null],
    ] as const) {
      await assertFails(
        setDoc(doc(db, RULES_PATH), { ...BOOKING_RULES, [field]: value }),
      );
    }
  });

  test('4 つのフィールドがそろっていないもの・ほかのフィールドを含むものは書けない', async () => {
    const db = staffDb();
    const { sameDayCutoffHours: _, ...missing } = BOOKING_RULES;
    await assertFails(setDoc(doc(db, RULES_PATH), missing));
    await assertFails(
      setDoc(doc(db, RULES_PATH), { ...BOOKING_RULES, extra: true }),
    );
    await asAdmin((db) => setDoc(doc(db, RULES_PATH), BOOKING_RULES));
    await assertFails(
      updateDoc(doc(db, RULES_PATH), { customerCancelDeadlineHour: deleteField() }),
    );
  });

  test('メンバーのドキュメントを消したアカウントは書けない', async () => {
    await asAdmin((db) => deleteDoc(doc(db, `${STORE_PATH}/members/${STAFF_UID}`)));
    await assertFails(setDoc(doc(staffDb(), RULES_PATH), BOOKING_RULES));
  });
});
