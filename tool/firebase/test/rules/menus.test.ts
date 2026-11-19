// メニューの書き込みのルール（#12。要件 54〜56、技術的な決定 6・8、テスト方針 6、
// #33 技術的な決定 11・テスト方針 5）。
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';

import {
  type RulesTestEnvironment,
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  collection,
  deleteDoc,
  deleteField,
  doc,
  runTransaction,
  serverTimestamp,
  setDoc,
  setLogLevel,
  updateDoc,
} from 'firebase/firestore';

import { STORE_ID } from '../../src/constants.ts';
import { MENU_IMAGE_KEYS } from '../../src/seed_data.ts';
import { TEST_PROJECT_ID } from '../../test_support/emulator_project.ts';

const STAFF_UID = 'staff-uid';
const CUSTOMER_UID = 'customer-uid';
const STORE_PATH = `stores/${STORE_ID}`;
const MENUS_PATH = `${STORE_PATH}/menus`;
/** すでにある、imageKey を持つメニュー。 */
const MENU_PATH = `${MENUS_PATH}/zenshin-60`;
/** すでにある、imageKey を持たないメニュー。 */
const PLAIN_MENU_PATH = `${MENUS_PATH}/plain`;
const CREATED_AT = Timestamp.fromDate(new Date('2026-01-01T00:00:00+09:00'));

/** アプリが追加のときに書く形（createdAt はサーバーの時刻）。 */
const newMenu = (fields: Record<string, unknown> = {}) => ({
  name: '腰の集中ケア',
  durationMinutes: 60,
  priceYen: 5000,
  isPublished: true,
  createdAt: serverTimestamp(),
  ...fields,
});

/** アプリが編集のときに書く項目（createdAt は書かない）。 */
const menuUpdate = (fields: Record<string, unknown> = {}) => ({
  name: '全身整体',
  durationMinutes: 90,
  priceYen: 7000,
  isPublished: false,
  ...fields,
});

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
    await setDoc(doc(db, MENU_PATH), {
      name: '全身整体',
      durationMinutes: 60,
      priceYen: 6000,
      isPublished: true,
      createdAt: CREATED_AT,
      imageKey: 'full_body',
    });
    await setDoc(doc(db, PLAIN_MENU_PATH), {
      name: '画像なし',
      durationMinutes: 30,
      priceYen: 3000,
      isPublished: true,
      createdAt: CREATED_AT,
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

/** スタッフとして、アプリと同じ形（自動の ID・トランザクション）でメニューを追加する。 */
function addAsStaff(data: Record<string, unknown>) {
  const db = staffDb();
  const ref = doc(collection(db, MENUS_PATH));
  return runTransaction(db, async (transaction) => {
    transaction.set(ref, data);
  });
}

/** スタッフとして、アプリと同じ形（トランザクションの update）でメニューを書き換える。 */
function updateAsStaff(path: string, data: Record<string, unknown>) {
  const db = staffDb();
  return runTransaction(db, async (transaction) => {
    transaction.update(doc(db, path), data);
  });
}

describe('誰がメニューを書けるか', () => {
  test('スタッフは、アプリと同じ形でメニューを追加・編集できる', async () => {
    await assertSucceeds(addAsStaff(newMenu()));
    await assertSucceeds(updateAsStaff(MENU_PATH, menuUpdate()));
  });

  test('お客さんはメニューを書けない', async () => {
    const db = customerDb();
    await assertFails(setDoc(doc(collection(db, MENUS_PATH)), newMenu()));
    await assertFails(updateDoc(doc(db, MENU_PATH), menuUpdate()));
    await assertFails(updateDoc(doc(db, MENU_PATH), { isPublished: false }));
  });

  test('ログインしていない人はメニューを書けない', async () => {
    const db = signedOutDb();
    await assertFails(setDoc(doc(collection(db, MENUS_PATH)), newMenu()));
    await assertFails(updateDoc(doc(db, MENU_PATH), menuUpdate()));
  });

  test('メンバーのドキュメントを消すと、次の操作からスタッフとして書けなくなる', async () => {
    await assertSucceeds(updateAsStaff(MENU_PATH, menuUpdate()));
    await asAdmin((db) =>
      deleteDoc(doc(db, `${STORE_PATH}/members/${STAFF_UID}`)),
    );
    await assertFails(updateAsStaff(MENU_PATH, menuUpdate({ priceYen: 8000 })));
  });

  test('スタッフでも、メニューを削除できない（要件 55）', async () => {
    await assertFails(deleteDoc(doc(staffDb(), MENU_PATH)));
  });

  test('ID の形が正しくないメニューは作れない', async () => {
    await assertFails(
      setDoc(doc(staffDb(), `${MENUS_PATH}/${'a'.repeat(41)}`), newMenu()),
    );
    await assertFails(
      setDoc(doc(staffDb(), `${MENUS_PATH}/bad.id`), newMenu()),
    );
  });
});

describe('書ける項目と値（要件 54）', () => {
  test('決められた項目以外を含むメニューを書けない', async () => {
    await assertFails(addAsStaff(newMenu({ note: '余分な項目' })));
    await assertFails(updateAsStaff(MENU_PATH, menuUpdate({ note: '余分な項目' })));
  });

  test('必須の項目が欠けたメニューを作れない', async () => {
    for (const field of ['name', 'durationMinutes', 'priceYen', 'isPublished', 'createdAt']) {
      const data: Record<string, unknown> = newMenu();
      delete data[field];
      await assertFails(addAsStaff(data));
    }
  });

  test('名前は空にできず、30 文字まで', async () => {
    await assertSucceeds(addAsStaff(newMenu({ name: 'あ'.repeat(30) })));
    await assertFails(addAsStaff(newMenu({ name: 'あ'.repeat(31) })));
    await assertFails(addAsStaff(newMenu({ name: '' })));
    await assertFails(addAsStaff(newMenu({ name: '　' })));
    await assertFails(addAsStaff(newMenu({ name: '全身\n整体' })));
    await assertFails(addAsStaff(newMenu({ name: 30 })));
    await assertFails(updateAsStaff(MENU_PATH, menuUpdate({ name: 'あ'.repeat(31) })));
  });

  test('所要時間は 30・60・90・120 分だけ', async () => {
    for (const minutes of [30, 60, 90, 120]) {
      await assertSucceeds(addAsStaff(newMenu({ durationMinutes: minutes })));
    }
    for (const minutes of [0, 45, 150, -30, 60.5, '60']) {
      await assertFails(addAsStaff(newMenu({ durationMinutes: minutes })));
    }
    await assertFails(updateAsStaff(MENU_PATH, menuUpdate({ durationMinutes: 45 })));
  });

  test('料金は 0 以上の整数', async () => {
    await assertSucceeds(addAsStaff(newMenu({ priceYen: 0 })));
    for (const price of [-1, -6000, 6000.5, '6000', null]) {
      await assertFails(addAsStaff(newMenu({ priceYen: price })));
    }
    await assertFails(updateAsStaff(MENU_PATH, menuUpdate({ priceYen: -1 })));
  });

  test('公開中かは真偽値', async () => {
    await assertSucceeds(addAsStaff(newMenu({ isPublished: false })));
    await assertFails(addAsStaff(newMenu({ isPublished: 'true' })));
  });
});

describe('追加した日時（createdAt。要件 56 の並び順）', () => {
  test('作るときは、サーバーの時刻にしなければならない', async () => {
    await assertFails(addAsStaff(newMenu({ createdAt: CREATED_AT })));
    await assertFails(
      addAsStaff(newMenu({ createdAt: Timestamp.fromDate(new Date('2099-01-01')) })),
    );
  });

  test('更新で変えられない', async () => {
    await assertFails(updateAsStaff(MENU_PATH, menuUpdate({ createdAt: serverTimestamp() })));
    await assertFails(updateAsStaff(MENU_PATH, menuUpdate({ createdAt: deleteField() })));
  });
});

describe('メニューの画像（imageKey。#33 要件 19・21、技術的な決定 11）', () => {
  test('5 つの値を書ける', async () => {
    for (const imageKey of MENU_IMAGE_KEYS) {
      await assertSucceeds(addAsStaff(newMenu({ imageKey })));
      await assertSucceeds(updateAsStaff(MENU_PATH, menuUpdate({ imageKey })));
    }
  });

  test('imageKey なしで作れる', async () => {
    await assertSucceeds(addAsStaff(newMenu()));
  });

  test('5 つ以外の値は書けない', async () => {
    for (const imageKey of ['neck', '', 'FULL_BODY', 'default', 3, null, true]) {
      await assertFails(addAsStaff(newMenu({ imageKey })));
      await assertFails(updateAsStaff(MENU_PATH, menuUpdate({ imageKey })));
    }
  });

  test('imageKey を持つメニューの更新で、imageKey を消せない', async () => {
    await assertFails(updateAsStaff(MENU_PATH, menuUpdate({ imageKey: deleteField() })));
    // set で丸ごと書き換えて imageKey を落とすこともできない。
    await assertFails(
      setDoc(doc(staffDb(), MENU_PATH), { ...menuUpdate(), createdAt: CREATED_AT }),
    );
  });

  test('imageKey を持つメニューは、imageKey を書かない更新では元の値が残り、更新できる', async () => {
    await assertSucceeds(updateAsStaff(MENU_PATH, menuUpdate()));
  });

  test('imageKey を持たないメニューは、imageKey なしのまま更新でき、あとから付けられる', async () => {
    await assertSucceeds(updateAsStaff(PLAIN_MENU_PATH, menuUpdate()));
    await assertSucceeds(
      updateAsStaff(PLAIN_MENU_PATH, menuUpdate({ imageKey: 'legs' })),
    );
    // 一度付けたら、消せない。
    await assertFails(
      updateAsStaff(PLAIN_MENU_PATH, menuUpdate({ imageKey: deleteField() })),
    );
  });
});
