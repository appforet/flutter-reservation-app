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
  setDoc,
  setLogLevel,
  updateDoc,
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
    for (const blank of [
      '\u3164',
      '\uFFA0',
      '\u115F',
      '\u1160',
      '\u2800',
      '\uFE0F',
      '\u0301',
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

  test('型の違うデータを書けない', async () => {
    await assertFails(write({ displayName: 123, isActive: true }));
    await assertFails(write({ displayName: '副院長', isActive: 'true' }));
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

describe('ルールを書いていないパス', () => {
  test('スタッフでも読み書きできない', async () => {
    await assertFails(
      setDoc(doc(staffDb(), `${STORE_PATH}/unknown/doc`), { any: 'data' }),
    );
    await assertFails(getDoc(doc(staffDb(), `${STORE_PATH}/unknown/doc`)));
    await assertFails(setDoc(doc(staffDb(), 'other/doc'), { any: 'data' }));
  });
});
