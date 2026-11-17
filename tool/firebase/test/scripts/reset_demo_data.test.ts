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
import { resetDemoData } from '../../src/reset_demo_data.ts';
import {
  grantStaffRole,
  revokeStaffRole,
} from '../../src/staff_role_store.ts';
import { TEST_PROJECT_ID } from '../../test_support/emulator_project.ts';

const jst = (text: string) => new Date(`${text}+09:00`);
// 2026-11-12 は木曜日。翌日以降の営業する日は 13（金）・14（土）・15（日）。
const NOW = jst('2026-11-12T09:00:00');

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
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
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
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`,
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
      assert.equal(data.customerName, '山田 花子');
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

  test('予約・占有の記録・休業日・変えられた設定が消えて、初期データに戻る', async () => {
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
    });
    await store.collection('settings').doc('businessHours').update({
      'tuesday.isOpen': false,
    });
    await store.collection('staffMembers').doc('another').set({
      displayName: '別の担当者',
      isActive: true,
    });
    await store.collection('members').doc('intruder').set({ role: 'staff' });

    await resetDemoData({ auth, firestore, now: NOW });

    assert.deepEqual(await dumpStore(), initial);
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

  test('デモ用スタッフアカウントがなければ作られ、初期値でログインできる', async () => {
    const result = await resetDemoData({ auth, firestore, now: NOW });

    assert.equal(result.staffAccount, 'created');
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

  test('変えられたメールアドレス・パスワード・表示名が初期値に戻る', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    await auth.updateUser(DEMO_STAFF.uid, {
      email: 'changed@example.com',
      password: 'changed-password',
      displayName: '書き換えられた名前',
      disabled: true,
    });
    // 空いた初期値のメールアドレスを、別のアカウントが取っていても戻せる。
    await auth.createUser({ email: DEMO_STAFF.email, password: 'squatter' });

    const result = await resetDemoData({ auth, firestore, now: NOW });

    assert.equal(result.staffAccount, 'restored');
    const user = await auth.getUser(DEMO_STAFF.uid);
    assert.equal(user.email, DEMO_STAFF.email);
    assert.equal(user.displayName, DEMO_STAFF.displayName);
    assert.equal(user.disabled, false);
    const signedIn = await signInWithPassword(
      DEMO_STAFF.email,
      DEMO_STAFF.password,
    );
    assert.equal(signedIn.localId, DEMO_STAFF.uid);
  });

  test('削除されたデモ用スタッフアカウントが、同じ UID で作り直される', async () => {
    await resetDemoData({ auth, firestore, now: NOW });
    await auth.deleteUser(DEMO_STAFF.uid);

    const result = await resetDemoData({ auth, firestore, now: NOW });

    assert.equal(result.staffAccount, 'created');
    assert.equal(
      (await auth.getUser(DEMO_STAFF.uid)).email,
      DEMO_STAFF.email,
    );
  });
});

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

  test('Auth に存在しないアカウントには付与しない', async () => {
    await assert.rejects(
      grantStaffRole({ auth, firestore, uid: 'no-such-user' }),
      { code: 'auth/user-not-found' },
    );
    const members = await store.collection('members').get();
    assert.equal(members.size, 0);
  });
});
