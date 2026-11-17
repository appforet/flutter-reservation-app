import type { Auth } from 'firebase-admin/auth';
import { type Firestore, Timestamp } from 'firebase-admin/firestore';

import { DEMO_STAFF, STORE_ID } from './constants.ts';
import { addMinutes, slotId } from './jst_time.ts';
import {
  BUSINESS_HOURS,
  MENUS,
  SEED_CREATED_AT,
  STAFF_MEMBER,
  STORE,
  buildSampleReservations,
} from './seed_data.ts';

/** Auth の一括削除（deleteUsers）と一覧（listUsers）の 1 回あたりの上限。 */
const AUTH_PAGE_SIZE = 1000;

export interface ResetResult {
  /** 削除したアカウントの数。 */
  readonly deletedAccounts: number;
  /** デモ用スタッフアカウントを作り直したか、初期値に戻したか。 */
  readonly staffAccount: 'created' | 'restored';
  /** 入れ直したサンプル予約の数。 */
  readonly sampleReservations: number;
}

/**
 * デモを初期状態に戻す（仕様書の要件 70・71）。何度実行しても同じ状態になる。
 *
 * @param params.now 現在時刻。サンプル予約を入れる日を決める。
 */
export async function resetDemoData({
  auth,
  firestore,
  now = new Date(),
}: {
  auth: Auth;
  firestore: Firestore;
  now?: Date;
}): Promise<ResetResult> {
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
async function deleteAccountsExceptDemoStaff(auth: Auth): Promise<number> {
  const uids: string[] = [];
  let pageToken: string | undefined;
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
async function restoreDemoStaffAccount(
  auth: Auth,
): Promise<ResetResult['staffAccount']> {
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
    if (!isUserNotFound(error)) {
      throw error;
    }
    await auth.createUser({ uid, ...properties });
    return 'created';
  }
}

function isUserNotFound(error: unknown): boolean {
  return (
    error instanceof Error &&
    'code' in error &&
    error.code === 'auth/user-not-found'
  );
}
