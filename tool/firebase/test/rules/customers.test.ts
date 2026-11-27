// お客さんのプロフィール（customers/{uid}）と次の会員番号（counters/memberNumber）のルール
// （#134 技術的な決定 1〜3、テスト方針 2・3）。
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import assert from 'node:assert/strict';

import {
  type RulesTestEnvironment,
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  deleteDoc,
  doc,
  getDoc,
  runTransaction,
  serverTimestamp,
  setDoc,
  setLogLevel,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

import { STORE_ID } from '../../src/constants.ts';
import { TEST_PROJECT_ID } from '../../test_support/emulator_project.ts';

const STAFF_UID = 'staff-uid';
const CUSTOMER_UID = 'customer-uid';
const OTHER_UID = 'other-customer-uid';
const STORE_PATH = `stores/${STORE_ID}`;
const COUNTER_PATH = `${STORE_PATH}/counters/memberNumber`;
const customerPath = (uid: string) => `${STORE_PATH}/customers/${uid}`;

/** ルールのテスト用の Firestore（SDK の Firestore と同じように使える）。 */
type TestFirestore = ReturnType<
  ReturnType<RulesTestEnvironment['authenticatedContext']>['firestore']
>;

/** お試しのお客さんのプロフィール（会員番号と時刻を除く）。 */
const GUEST_FIELDS = {
  lastName: 'ゲスト',
  firstName: 'A1B2',
  lastNameKana: '',
  firstNameKana: '',
  phoneNumber: '',
  birthDate: null,
  bodyNote: '',
};

/** すべての項目を埋めたプロフィール（会員番号と時刻を除く）。 */
const FULL_FIELDS = {
  lastName: '山田',
  firstName: '花子',
  lastNameKana: 'ヤマダ',
  firstNameKana: 'ハナコ',
  phoneNumber: '09012345678',
  birthDate: '1980-04-12',
  bodyNote: '腰痛があります。\n妊娠中です。',
};

const newCustomer = (memberNumber: number, fields: object = GUEST_FIELDS) => ({
  memberNumber,
  ...fields,
  createdAt: serverTimestamp(),
  updatedAt: serverTimestamp(),
});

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

const dbOf = (uid: string) => testEnv.authenticatedContext(uid).firestore();
const customerDb = () => dbOf(CUSTOMER_UID);
const signedOutDb = () => testEnv.unauthenticatedContext().firestore();

/**
 * アプリ（ProfileRepository.createProfileIfAbsent）と同じ手順で、[uid] のプロフィールを作る。
 * 次の会員番号とプロフィールをトランザクションの中で読み、なければ作る。
 */
function createLikeApp(db: TestFirestore, uid: string, fields: object = GUEST_FIELDS) {
  return runTransaction(db, async (transaction) => {
    const customerRef = doc(db, customerPath(uid));
    const counterRef = doc(db, COUNTER_PATH);
    const customer = await transaction.get(customerRef);
    const counter = await transaction.get(counterRef);
    if (customer.exists()) return false;
    const memberNumber = (counter.data()?.next as number | undefined) ?? 1;
    transaction
      .set(customerRef, newCustomer(memberNumber, fields))
      .set(counterRef, { next: memberNumber + 1 });
    return true;
  });
}

/** プロフィールとカウンターを、[memberNumber] と [next] で一緒に書く。 */
function writeBoth(
  db: TestFirestore,
  uid: string,
  { memberNumber, next, fields = GUEST_FIELDS }: { memberNumber: number; next: number; fields?: object },
) {
  const batch = writeBatch(db);
  batch.set(doc(db, customerPath(uid)), newCustomer(memberNumber, fields));
  batch.set(doc(db, COUNTER_PATH), { next });
  return batch.commit();
}

/** 管理者として、[uid] のプロフィールを会員番号 [memberNumber] で置き、カウンターを進める。 */
async function seedCustomer(uid: string, memberNumber: number) {
  await asAdmin(async (db) => {
    await setDoc(doc(db, customerPath(uid)), {
      memberNumber,
      ...GUEST_FIELDS,
      createdAt: Timestamp.fromDate(new Date('2026-11-01T00:00:00Z')),
      updatedAt: Timestamp.fromDate(new Date('2026-11-01T00:00:00Z')),
    });
    await setDoc(doc(db, COUNTER_PATH), { next: memberNumber + 1 });
  });
}

async function readAsAdmin(path: string) {
  let data: Record<string, unknown> | undefined;
  await asAdmin(async (db) => {
    data = (await getDoc(doc(db, path))).data();
  });
  return data;
}

describe('作成と会員番号（#134 要件 7・8）', () => {
  test('ドキュメントがないときは会員番号 1（000001）で作り、next が 2 になる', async () => {
    assert.equal(await assertSucceeds(createLikeApp(customerDb(), CUSTOMER_UID)), true);

    assert.equal((await readAsAdmin(customerPath(CUSTOMER_UID)))?.memberNumber, 1);
    assert.deepEqual(await readAsAdmin(COUNTER_PATH), { next: 2 });
  });

  test('会員番号は next から付き、next が 1 つ増える', async () => {
    await seedCustomer(OTHER_UID, 41);

    await assertSucceeds(createLikeApp(customerDb(), CUSTOMER_UID, FULL_FIELDS));

    assert.equal((await readAsAdmin(customerPath(CUSTOMER_UID)))?.memberNumber, 42);
    assert.deepEqual(await readAsAdmin(COUNTER_PATH), { next: 43 });
  });

  test('すでにプロフィールがあれば、アプリの手順は何も書かずに成功する', async () => {
    await seedCustomer(CUSTOMER_UID, 5);

    assert.equal(await assertSucceeds(createLikeApp(customerDb(), CUSTOMER_UID)), false);
    assert.deepEqual(await readAsAdmin(COUNTER_PATH), { next: 6 });
  });

  test('会員番号が next と違う作成を拒む', async () => {
    await assertFails(writeBoth(customerDb(), CUSTOMER_UID, { memberNumber: 2, next: 3 }));
  });

  test('next を進めない作成（カウンターを書かない・同じ値で書く）を拒む', async () => {
    const db = customerDb();
    await assertFails(setDoc(doc(db, customerPath(CUSTOMER_UID)), newCustomer(1)));
    await assertFails(writeBoth(db, CUSTOMER_UID, { memberNumber: 1, next: 1 }));
  });

  test('next を 2 つ以上進める作成を拒む', async () => {
    await assertFails(writeBoth(customerDb(), CUSTOMER_UID, { memberNumber: 1, next: 3 }));
  });

  test('ほかの人のプロフィールは作れない', async () => {
    await assertFails(writeBoth(customerDb(), OTHER_UID, { memberNumber: 1, next: 2 }));
  });

  test('ログインしていない人は作れない', async () => {
    await assertFails(writeBoth(signedOutDb(), CUSTOMER_UID, { memberNumber: 1, next: 2 }));
  });
});

describe('次の会員番号（counters/memberNumber）', () => {
  test('ログインしている人は読める。ログインしていない人は読めない', async () => {
    await seedCustomer(OTHER_UID, 1);

    await assertSucceeds(getDoc(doc(customerDb(), COUNTER_PATH)));
    await assertFails(getDoc(doc(signedOutDb(), COUNTER_PATH)));
  });

  test('プロフィールのない人も、next だけを進める書き込みはできない', async () => {
    await assertFails(setDoc(doc(customerDb(), COUNTER_PATH), { next: 2 }));
  });

  test('プロフィールを持つ人が、next だけを進める書き込みを拒む', async () => {
    await seedCustomer(CUSTOMER_UID, 1);

    await assertFails(setDoc(doc(customerDb(), COUNTER_PATH), { next: 3 }));
  });

  test('プロフィールを持つ人が、ほかの人の customers と一緒に next を進める書き込みを拒む', async () => {
    await seedCustomer(CUSTOMER_UID, 1);

    await assertFails(writeBoth(customerDb(), OTHER_UID, { memberNumber: 2, next: 3 }));
  });

  test('next 以外の項目は書けない', async () => {
    const db = customerDb();
    const batch = writeBatch(db);
    batch.set(doc(db, customerPath(CUSTOMER_UID)), newCustomer(1));
    batch.set(doc(db, COUNTER_PATH), { next: 2, extra: true });
    await assertFails(batch.commit());
  });
});

describe('読み取り', () => {
  beforeEach(async () => {
    await seedCustomer(CUSTOMER_UID, 1);
  });

  test('本人とスタッフは読める', async () => {
    await assertSucceeds(getDoc(doc(customerDb(), customerPath(CUSTOMER_UID))));
    await assertSucceeds(getDoc(doc(dbOf(STAFF_UID), customerPath(CUSTOMER_UID))));
  });

  test('ほかのお客さんとログインしていない人は読めない', async () => {
    await assertFails(getDoc(doc(dbOf(OTHER_UID), customerPath(CUSTOMER_UID))));
    await assertFails(getDoc(doc(signedOutDb(), customerPath(CUSTOMER_UID))));
  });
});

describe('変更と削除', () => {
  beforeEach(async () => {
    await seedCustomer(CUSTOMER_UID, 1);
  });

  const edit = (fields: object) => ({
    ...FULL_FIELDS,
    updatedAt: serverTimestamp(),
    ...fields,
  });

  test('本人は、項目を変えられる', async () => {
    await assertSucceeds(
      updateDoc(doc(customerDb(), customerPath(CUSTOMER_UID)), edit({})),
    );
  });

  test('ドキュメントがないとき（毎日のリセットで消えたなど）の変更は、permission-denied で拒む', async () => {
    // 本人の、まだないプロフィールへの update。アプリはこの拒否を認証の失効として扱って
    // しまうので、保存の前にトランザクションの中で読み、ないときは書かない（PR #141 のレビュー）。
    const error = await assertFails(
      updateDoc(doc(dbOf(OTHER_UID), customerPath(OTHER_UID)), edit({})),
    );
    assert.equal((error as { code?: string }).code, 'permission-denied');
  });

  test('ドキュメントがなくても、本人は読める（ないと分かる）', async () => {
    const snapshot = await assertSucceeds(
      getDoc(doc(dbOf(OTHER_UID), customerPath(OTHER_UID))),
    );
    assert.equal(snapshot.exists(), false);
  });

  test('本人以外（スタッフ・ほかのお客さん）は変えられない', async () => {
    for (const uid of [STAFF_UID, OTHER_UID]) {
      await assertFails(
        updateDoc(doc(dbOf(uid), customerPath(CUSTOMER_UID)), edit({})),
      );
    }
  });

  test('会員番号と作った時刻は変えられない', async () => {
    const ref = doc(customerDb(), customerPath(CUSTOMER_UID));
    await assertFails(updateDoc(ref, edit({ memberNumber: 2 })));
    await assertFails(updateDoc(ref, edit({ createdAt: serverTimestamp() })));
  });

  test('保存した時刻は、サーバーの時刻にする', async () => {
    await assertFails(
      updateDoc(
        doc(customerDb(), customerPath(CUSTOMER_UID)),
        edit({ updatedAt: Timestamp.fromDate(new Date('2026-01-01T00:00:00Z')) }),
      ),
    );
  });

  test('空の文字列の名・カナ・電話番号・お身体についてと、生年月日なしを受け付ける', async () => {
    await assertSucceeds(
      updateDoc(
        doc(customerDb(), customerPath(CUSTOMER_UID)),
        edit({
          firstName: '',
          lastNameKana: '',
          firstNameKana: '',
          phoneNumber: '',
          birthDate: null,
          bodyNote: '',
        }),
      ),
    );
  });

  test('長さの上限（姓・名 20、カナ 20、お身体について 500）ちょうどは受け付ける', async () => {
    await assertSucceeds(
      updateDoc(
        doc(customerDb(), customerPath(CUSTOMER_UID)),
        edit({
          lastName: 'あ'.repeat(20),
          firstName: 'い'.repeat(20),
          lastNameKana: 'ア'.repeat(19) + 'ー',
          firstNameKana: 'ヴ'.repeat(20),
          phoneNumber: '0312345678',
          bodyNote: 'あ'.repeat(500),
        }),
      ),
    );
  });

  const invalidFields: [string, object][] = [
    ['姓が空', { lastName: '' }],
    ['姓が空白だけ', { lastName: '　' }],
    ['姓が 21 文字', { lastName: 'あ'.repeat(21) }],
    ['姓に改行', { lastName: '山\n田' }],
    // アプリは表示名からこれらの文字を除いて作る（profile_seed.dart。PR #139 のレビュー）。
    ['姓に向きを変える文字', { lastName: '山田\u200F花子' }],
    ['姓が見えない文字だけ', { lastName: '\u200B\u200B' }],
    ['名が 21 文字', { firstName: 'い'.repeat(21) }],
    ['名が空白だけ', { firstName: ' ' }],
    ['セイがひらがな', { lastNameKana: 'やまだ' }],
    ['メイが 21 文字', { firstNameKana: 'ア'.repeat(21) }],
    ['セイが半角カナ', { lastNameKana: 'ﾔﾏﾀﾞ' }],
    ['電話番号にハイフン', { phoneNumber: '090-1234-5678' }],
    ['電話番号が 0 で始まらない', { phoneNumber: '9012345678' }],
    ['電話番号が 9 桁', { phoneNumber: '012345678' }],
    ['電話番号が 12 桁', { phoneNumber: '090123456789' }],
    ['お身体についてが 501 文字', { bodyNote: 'あ'.repeat(501) }],
    ['会員番号が文字列', { memberNumber: '1' }],
    ['決められていない項目', { email: 'a@example.com' }],
  ];
  for (const [name, fields] of invalidFields) {
    test(`形や長さの外の値を拒む: ${name}`, async () => {
      await assertFails(
        updateDoc(doc(customerDb(), customerPath(CUSTOMER_UID)), edit(fields)),
      );
    });
  }

  test('生年月日は 1900-01-01 を受け付け、1899-12-31 と形の違う文字列を拒む', async () => {
    const ref = doc(customerDb(), customerPath(CUSTOMER_UID));
    await assertSucceeds(updateDoc(ref, edit({ birthDate: '1900-01-01' })));
    for (const birthDate of ['1899-12-31', '1980/04/12', '1980-4-12', '19800412', 19800412]) {
      await assertFails(updateDoc(ref, edit({ birthDate })));
    }
  });

  test('作るときも、形や長さの外の値を拒む', async () => {
    await testEnv.clearFirestore();
    await assertFails(
      writeBoth(customerDb(), CUSTOMER_UID, {
        memberNumber: 1,
        next: 2,
        fields: { ...GUEST_FIELDS, lastName: '' },
      }),
    );
  });

  test('誰も消せない（本人・スタッフ）', async () => {
    for (const uid of [CUSTOMER_UID, STAFF_UID]) {
      await assertFails(deleteDoc(doc(dbOf(uid), customerPath(CUSTOMER_UID))));
    }
    await assertFails(deleteDoc(doc(customerDb(), COUNTER_PATH)));
  });
});
