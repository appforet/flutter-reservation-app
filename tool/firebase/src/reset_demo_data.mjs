import { Timestamp } from 'firebase-admin/firestore';

import { DEMO_STAFF, STORE_ID } from './constants.mjs';
import { addMinutes, slotId } from './jst_time.mjs';
import {
  BUSINESS_HOURS,
  MENUS,
  SEED_CREATED_AT,
  STAFF_MEMBER,
  STORE,
  buildSampleReservations,
} from './seed_data.mjs';

/** Auth の一括削除（deleteUsers）と一覧（listUsers）の 1 回あたりの上限。 */
const AUTH_PAGE_SIZE = 1000;

/**
 * デモを初期状態に戻す（仕様書の要件 70・71）。何度実行しても同じ状態になる。
 *
 * @param {object} params
 * @param {import('firebase-admin/auth').Auth} params.auth
 * @param {import('firebase-admin/firestore').Firestore} params.firestore
 * @param {Date} [params.now] 現在時刻。サンプル予約を入れる日を決める。
 * @returns {Promise<{ deletedAccounts: number, staffAccount: 'created' | 'restored', sampleReservations: number }>}
 */
export async function resetDemoData({ auth, firestore, now = new Date() }) {
  const deletedAccounts = await deleteAccountsExceptDemoStaff(auth);
  const staffAccount = await restoreDemoStaffAccount(auth);

  const store = firestore.doc(`stores/${STORE_ID}`);
  // 予約・占有の記録・設定・メンバーを、店舗ごとまとめて消してから入れ直す。
  await firestore.recursiveDelete(store);

  const batch = firestore.batch();
  batch.set(store, STORE);
  batch.set(store.collection('members').doc(DEMO_STAFF.uid), {
    role: 'staff',
  });
  batch.set(store.collection('settings').doc('businessHours'), BUSINESS_HOURS);
  MENUS.forEach(({ id, ...menu }, index) => {
    batch.set(store.collection('menus').doc(id), {
      ...menu,
      isPublished: true,
      // 並び順（追加した順）が配列の順になるよう、1 分ずつずらす。
      createdAt: Timestamp.fromDate(addMinutes(SEED_CREATED_AT, index)),
    });
  });
  const { id: staffMemberId, ...staffMember } = STAFF_MEMBER;
  const staffMemberRef = store.collection('staffMembers').doc(staffMemberId);
  batch.set(staffMemberRef, staffMember);

  const reservations = buildSampleReservations(now);
  for (const reservation of reservations) {
    batch.set(store.collection('reservations').doc(reservation.id), {
      ...reservation.data,
      startAt: Timestamp.fromDate(reservation.data.startAt),
      endAt: Timestamp.fromDate(reservation.data.endAt),
      createdAt: Timestamp.fromDate(reservation.data.createdAt),
    });
    for (const startAt of reservation.slotStarts) {
      batch.set(staffMemberRef.collection('slots').doc(slotId(startAt)), {
        startAt: Timestamp.fromDate(startAt),
        reservationId: reservation.id,
      });
    }
  }
  await batch.commit();

  return {
    deletedAccounts,
    staffAccount,
    sampleReservations: reservations.length,
  };
}

/** 匿名アカウントを含め、デモ用スタッフ以外のアカウントをすべて削除する。 */
async function deleteAccountsExceptDemoStaff(auth) {
  const uids = [];
  let pageToken;
  do {
    const page = await auth.listUsers(AUTH_PAGE_SIZE, pageToken);
    for (const user of page.users) {
      if (user.uid !== DEMO_STAFF.uid) {
        uids.push(user.uid);
      }
    }
    pageToken = page.pageToken;
  } while (pageToken);

  for (let i = 0; i < uids.length; i += AUTH_PAGE_SIZE) {
    const result = await auth.deleteUsers(uids.slice(i, i + AUTH_PAGE_SIZE));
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

/**
 * デモ用スタッフアカウントのメールアドレス・パスワード・表示名を初期値に戻す。
 * アカウントがなければ、同じ UID で作り直す。
 *
 * 先に他のアカウントをすべて削除しているので、初期値のメールアドレスを
 * 別のアカウントが使っていて失敗することはない。
 */
async function restoreDemoStaffAccount(auth) {
  const { uid, email, password, displayName } = DEMO_STAFF;
  const properties = {
    email,
    password,
    displayName,
    emailVerified: false,
    disabled: false,
  };
  try {
    await auth.updateUser(uid, properties);
    return 'restored';
  } catch (error) {
    if (error.code !== 'auth/user-not-found') {
      throw error;
    }
    await auth.createUser({ uid, ...properties });
    return 'created';
  }
}
