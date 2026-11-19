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
  orderBy,
  query,
  setDoc,
  setLogLevel,
  Timestamp,
  updateDoc,
  where,
} from 'firebase/firestore';

import { STORE_ID } from '../../src/constants.ts';
import { TEST_PROJECT_ID } from '../../test_support/emulator_project.ts';

const STAFF_UID = 'staff-uid';
const CUSTOMER_UID = 'customer-uid';
const STORE_PATH = `stores/${STORE_ID}`;
const STAFF_MEMBER_PATH = `${STORE_PATH}/staffMembers/incho`;
const VALID_STAFF_MEMBER = { displayName: '院長', isActive: true };

/** ルールのテスト用の Firestore（SDK の Firestore と同じように使える）。 */
type TestFirestore = ReturnType<
  ReturnType<RulesTestEnvironment['authenticatedContext']>['firestore']
>;

let testEnv: RulesTestEnvironment;

before(async () => {
  // 拒否されることを確かめるテストのたびに SDK が出す警告を止める。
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
    await setDoc(doc(db, STAFF_MEMBER_PATH), VALID_STAFF_MEMBER);
  });
});

/** ルールを通さずに読み書きする（開発者用のスクリプトと同じ立場）。 */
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

describe('担当者（staffMembers）', () => {
  test('その店舗のスタッフは、担当者を追加・変更できる', async () => {
    await assertSucceeds(
      setDoc(doc(staffDb(), `${STORE_PATH}/staffMembers/new`), {
        displayName: '副院長',
        isActive: true,
      }),
    );
    await assertSucceeds(
      updateDoc(doc(staffDb(), STAFF_MEMBER_PATH), { isActive: false }),
    );
  });

  test('メンバーのドキュメントがないアカウントは、担当者を書けない', async () => {
    await assertFails(
      setDoc(doc(customerDb(), `${STORE_PATH}/staffMembers/new`), {
        displayName: '副院長',
        isActive: true,
      }),
    );
    await assertFails(
      updateDoc(doc(customerDb(), STAFF_MEMBER_PATH), { isActive: false }),
    );
    await assertFails(
      setDoc(doc(signedOutDb(), STAFF_MEMBER_PATH), VALID_STAFF_MEMBER),
    );
  });

  test('メンバーのドキュメントを消すと、次の操作からスタッフとして書けなくなる', async () => {
    const db = staffDb();
    await assertSucceeds(
      updateDoc(doc(db, STAFF_MEMBER_PATH), { displayName: '院長 A' }),
    );

    await asAdmin((adminDb) =>
      deleteDoc(doc(adminDb, `${STORE_PATH}/members/${STAFF_UID}`)),
    );

    // 同じログイン状態（同じトークン）のままでも、すぐに拒否される。
    await assertFails(
      updateDoc(doc(db, STAFF_MEMBER_PATH), { displayName: '院長 B' }),
    );
  });

  test('role が staff ではないメンバーは、担当者を書けない', async () => {
    await asAdmin((db) =>
      setDoc(doc(db, `${STORE_PATH}/members/${CUSTOMER_UID}`), {
        role: 'viewer',
      }),
    );
    await assertFails(
      updateDoc(doc(customerDb(), STAFF_MEMBER_PATH), { isActive: false }),
    );
  });

  test('別の店舗のスタッフは、この店舗の担当者を書けない', async () => {
    const otherStoreStaff = 'other-store-staff';
    await asAdmin((db) =>
      setDoc(doc(db, `stores/other-store/members/${otherStoreStaff}`), {
        role: 'staff',
      }),
    );
    const db = testEnv.authenticatedContext(otherStoreStaff).firestore();
    await assertFails(
      updateDoc(doc(db, STAFF_MEMBER_PATH), { isActive: false }),
    );
  });

  test('スタッフでも担当者を削除できない', async () => {
    await assertFails(deleteDoc(doc(staffDb(), STAFF_MEMBER_PATH)));
  });

  test('ログインしていれば担当者を読める。ログインしていなければ読めない', async () => {
    await assertSucceeds(getDoc(doc(customerDb(), STAFF_MEMBER_PATH)));
    await assertSucceeds(
      getDocs(collection(customerDb(), `${STORE_PATH}/staffMembers`)),
    );
    await assertFails(getDoc(doc(signedOutDb(), STAFF_MEMBER_PATH)));
  });
});

describe('書けるデータの項目と大きさの制限', () => {
  const write = (data: Record<string, unknown>) =>
    setDoc(doc(staffDb(), `${STORE_PATH}/staffMembers/new`), data);

  test('決められた項目以外を含むデータを書けない', async () => {
    await assertFails(write({ ...VALID_STAFF_MEMBER, note: '余分な項目' }));
    await assertFails(
      updateDoc(doc(staffDb(), STAFF_MEMBER_PATH), { note: '余分な項目' }),
    );
  });

  test('必須の項目が欠けたデータを書けない', async () => {
    await assertFails(write({ displayName: '副院長' }));
    await assertFails(write({ isActive: true }));
  });

  test('大きさの制限を超えるデータを書けない', async () => {
    await assertSucceeds(write({ displayName: 'あ'.repeat(30), isActive: true }));
    await assertFails(write({ displayName: 'あ'.repeat(31), isActive: true }));
    await assertFails(write({ displayName: '', isActive: true }));
  });

  test('長さは UTF-16 の単位で数える（Dart の String.length と同じ）', async () => {
    // 「𠮷」と絵文字は、1 文字が 2 単位。
    await assertSucceeds(
      write({ displayName: 'あ'.repeat(28) + '𠮷', isActive: true }),
    );
    await assertFails(
      write({ displayName: 'あ'.repeat(29) + '𠮷', isActive: true }),
    );
    await assertSucceeds(write({ displayName: '😀'.repeat(15), isActive: true }));
    await assertFails(write({ displayName: '😀'.repeat(16), isActive: true }));
  });

  test('空白だけの文字列を、必須の文字列として書けない', async () => {
    await assertFails(write({ displayName: ' ', isActive: true }));
    await assertFails(write({ displayName: '　', isActive: true }));
    await assertFails(write({ displayName: ' \t\n　', isActive: true }));
    await assertSucceeds(write({ displayName: '副 院長', isActive: true }));
  });

  test('見えない文字（ゼロ幅スペース・制御文字など）だけの文字列を、必須の文字列として書けない', async () => {
    await assertFails(write({ displayName: '\u200B', isActive: true }));
    await assertFails(write({ displayName: '\uFEFF', isActive: true }));
    await assertFails(write({ displayName: '\u2060', isActive: true }));
    await assertFails(write({ displayName: '\u0000', isActive: true }));
    await assertFails(write({ displayName: ' \u200B　\u200D', isActive: true }));
    // ハングルのフィラー、点字の空白、単独の結合文字・異体字セレクタ。
    // U+061C・U+2066〜U+2069・U+E0001 は、エミュレータの Unicode の表では書式文字に分類されないので、
    // 符号位置で直接弾いていることを確かめる。
    for (const blank of [
      '\u3164',
      '\uFFA0',
      '\u115F',
      '\u1160',
      '\u2800',
      '\uFE0F',
      '\u0301',
      '\u061C',
      '\u2066',
      '\u2067',
      '\u2068',
      '\u2069',
      '\u00AD',
      '\uFFFC',
      '\u{E0001}',
      '\u{1D173}',
    ]) {
      await assertFails(write({ displayName: blank, isActive: true }));
    }
    // 見える文字と一緒なら書ける（絵文字をつなぐゼロ幅接合子、濁点の結合文字、ハングルなど）。
    await assertSucceeds(
      write({ displayName: '副院長\u200D', isActive: true }),
    );
    await assertSucceeds(write({ displayName: 'か\u3099', isActive: true }));
    await assertSucceeds(write({ displayName: '김', isActive: true }));
    await assertSucceeds(write({ displayName: '⠁', isActive: true }));
  });

  test('表示を崩す文字（改行・タブ・文字の並びの向きを変える文字）を含む文字列を書けない', async () => {
    for (const text of [
      '副\n院長',
      '\n'.repeat(29) + 'a',
      '副\t院長',
      '副院長\r',
      '副\u2028院長',
      '副\u2029院長',
      '副\u0085院長',
      '\u202E副院長',
      '副\u2066院長\u2069',
      '副\u200F院長',
    ]) {
      await assertFails(write({ displayName: text, isActive: true }));
    }
    // 空白（半角・全角）は、見える文字と一緒なら書ける。
    await assertSucceeds(write({ displayName: '副 院長　補佐', isActive: true }));
  });

  test('型の違うデータを書けない', async () => {
    await assertFails(write({ displayName: 123, isActive: true }));
    await assertFails(write({ displayName: '副院長', isActive: 'true' }));
  });
});

describe('ドキュメント ID の制限', () => {
  const create = (id: string) =>
    setDoc(doc(staffDb(), `stores/${STORE_ID}/staffMembers/${id}`), {
      displayName: '副院長',
      isActive: true,
    });

  test('英数字・ハイフン・アンダースコアで 40 文字までの ID の担当者だけ作れる', async () => {
    await assertSucceeds(create('AbCdEfGhIjKlMnOpQrSt'));
    await assertSucceeds(create('a'.repeat(40)));
    await assertSucceeds(create('fuku-incho_2'));
    await assertFails(create('a'.repeat(41)));
    await assertFails(create('a'.repeat(1400)));
    await assertFails(create('副院長'));
    await assertFails(create('a b'));
    await assertFails(create('a.b'));
  });

  test('開発者が別の形式の ID で作った担当者も、スタッフは変更できる', async () => {
    const path = `stores/${STORE_ID}/staffMembers/院長`;
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), path), VALID_STAFF_MEMBER);
    });
    await assertSucceeds(updateDoc(doc(staffDb(), path), { isActive: false }));
    await assertFails(updateDoc(doc(staffDb(), path), { displayName: '' }));
  });
});

describe('メンバー（members）', () => {
  const memberPath = (uid: string) => `${STORE_PATH}/members/${uid}`;

  test('アプリからメンバーのドキュメントを書けない', async () => {
    // お客さんが自分をスタッフにする。
    await assertFails(
      setDoc(doc(customerDb(), memberPath(CUSTOMER_UID)), { role: 'staff' }),
    );
    // スタッフでも、他の人を追加・自分のものを変更・削除できない。
    await assertFails(
      setDoc(doc(staffDb(), memberPath(CUSTOMER_UID)), { role: 'staff' }),
    );
    await assertFails(
      updateDoc(doc(staffDb(), memberPath(STAFF_UID)), { role: 'owner' }),
    );
    await assertFails(deleteDoc(doc(staffDb(), memberPath(STAFF_UID))));
    await assertFails(
      setDoc(doc(signedOutDb(), memberPath('anyone')), { role: 'staff' }),
    );
  });

  test('自分のメンバーのドキュメントだけ読める（ない場合も読みにいける）', async () => {
    await assertSucceeds(getDoc(doc(staffDb(), memberPath(STAFF_UID))));
    await assertSucceeds(getDoc(doc(customerDb(), memberPath(CUSTOMER_UID))));
    await assertFails(getDoc(doc(customerDb(), memberPath(STAFF_UID))));
    await assertFails(getDocs(collection(staffDb(), `${STORE_PATH}/members`)));
    await assertFails(getDoc(doc(signedOutDb(), memberPath(STAFF_UID))));
  });
});

describe('店舗（stores）', () => {
  test('ログインしていれば店舗を読める。ログインしていなければ読めない', async () => {
    await assertSucceeds(getDoc(doc(customerDb(), STORE_PATH)));
    await assertFails(getDoc(doc(signedOutDb(), STORE_PATH)));
  });

  test('アプリから店舗を書けない', async () => {
    await assertFails(updateDoc(doc(staffDb(), STORE_PATH), { name: '変更' }));
    await assertFails(
      setDoc(doc(staffDb(), 'stores/new-store'), { name: '新しい店舗' }),
    );
    await assertFails(deleteDoc(doc(staffDb(), STORE_PATH)));
  });
});

describe('お客さんが予約の流れで読むデータ（メニュー・営業時間・休業日・占有の記録）', () => {
  const MENU_PATH = `${STORE_PATH}/menus/zenshin-60`;
  const HOURS_PATH = `${STORE_PATH}/settings/businessHours`;
  const CLOSED_DAY_PATH = `${STORE_PATH}/dateOverrides/2026-11-25`;
  // 日本時間 2026-11-13 10:00（技術的な決定 48 の形の ID）。
  const SLOT_START = new Date('2026-11-13T10:00:00+09:00');
  const SLOT_PATH = `${STAFF_MEMBER_PATH}/slots/${SLOT_START.getTime() / 1000}`;

  beforeEach(async () => {
    await asAdmin(async (db) => {
      await setDoc(doc(db, MENU_PATH), {
        name: '全身整体',
        durationMinutes: 60,
        priceYen: 6000,
        isPublished: true,
        createdAt: Timestamp.fromDate(new Date('2026-01-01T00:00:00+09:00')),
        imageKey: 'full_body',
      });
      await setDoc(doc(db, HOURS_PATH), {
        monday: { isOpen: false, openTime: '10:00', closeTime: '19:00' },
      });
      await setDoc(doc(db, CLOSED_DAY_PATH), {
        date: '2026-11-25',
        isClosed: true,
      });
      await setDoc(doc(db, SLOT_PATH), {
        startAt: Timestamp.fromDate(SLOT_START),
        reservationId: 'sample-1',
      });
    });
  });

  test('お客さんは、アプリと同じ読み方で読める', async () => {
    const db = customerDb();
    await assertSucceeds(
      getDocs(query(collection(db, `${STORE_PATH}/menus`), orderBy('createdAt'))),
    );
    await assertSucceeds(getDoc(doc(db, HOURS_PATH)));
    await assertSucceeds(
      getDocs(
        query(
          collection(db, `${STORE_PATH}/dateOverrides`),
          where('date', '>=', '2026-11-13'),
          where('date', '<=', '2026-12-12'),
        ),
      ),
    );
    await assertSucceeds(
      getDocs(
        query(
          collection(db, `${STORE_PATH}/staffMembers`),
          where('isActive', '==', true),
        ),
      ),
    );
    await assertSucceeds(
      getDocs(
        query(
          collection(db, `${STAFF_MEMBER_PATH}/slots`),
          where('startAt', '>=', Timestamp.fromDate(new Date('2026-11-13T00:00:00+09:00'))),
          where('startAt', '<', Timestamp.fromDate(new Date('2026-12-13T00:00:00+09:00'))),
        ),
      ),
    );
  });

  test('ログインしていなければ読めない', async () => {
    const db = signedOutDb();
    await assertFails(getDoc(doc(db, MENU_PATH)));
    await assertFails(getDoc(doc(db, HOURS_PATH)));
    await assertFails(getDoc(doc(db, CLOSED_DAY_PATH)));
    await assertFails(getDoc(doc(db, SLOT_PATH)));
  });

  test('営業時間のほかの設定のドキュメントは読めない', async () => {
    await asAdmin((db) =>
      setDoc(doc(db, `${STORE_PATH}/settings/other`), { any: 'data' }),
    );
    await assertFails(getDoc(doc(customerDb(), `${STORE_PATH}/settings/other`)));
  });

  test('まだ書き込みのルールがないので、スタッフでも書けない（#9・#10・#12・#13 で足す）', async () => {
    const db = staffDb();
    await assertFails(updateDoc(doc(db, MENU_PATH), { priceYen: 7000 }));
    await assertFails(
      updateDoc(doc(db, HOURS_PATH), {
        monday: { isOpen: true, openTime: '10:00', closeTime: '19:00' },
      }),
    );
    await assertFails(deleteDoc(doc(db, CLOSED_DAY_PATH)));
    await assertFails(
      setDoc(doc(db, `${STAFF_MEMBER_PATH}/slots/1794448800`), {
        startAt: Timestamp.fromDate(new Date('2026-11-13T11:00:00+09:00')),
        reservationId: 'x',
      }),
    );
    await assertFails(deleteDoc(doc(customerDb(), SLOT_PATH)));
  });
});

describe('ルールを書いていないパス', () => {
  test('スタッフでも読み書きできない', async () => {
    await assertFails(
      setDoc(doc(staffDb(), `${STORE_PATH}/unknown/doc`), { any: 'data' }),
    );
    await assertFails(getDoc(doc(staffDb(), `${STORE_PATH}/unknown/doc`)));
    await assertFails(setDoc(doc(staffDb(), 'other/doc'), { any: 'data' }));
  });
});
