import type { Auth } from 'firebase-admin/auth';
import type { DocumentReference, Firestore } from 'firebase-admin/firestore';

import { STORE_ID } from './constants.ts';

function memberRef(firestore: Firestore, uid: string): DocumentReference {
  return firestore.doc(`stores/${STORE_ID}/members/${uid}`);
}

/**
 * アカウントにスタッフの役割を付ける（メンバーのドキュメントを作る）。
 * UID の打ち間違いに気づけるよう、Auth にないアカウントには付けない。
 */
export async function grantStaffRole({
  auth,
  firestore,
  uid,
}: {
  auth: Auth;
  firestore: Firestore;
  uid: string;
}): Promise<void> {
  await auth.getUser(uid);
  await memberRef(firestore, uid).set({ role: 'staff' });
}

/**
 * アカウントからスタッフの役割を外す（メンバーのドキュメントを消す）。
 * 削除済みのアカウントのものも消せるよう、Auth にあるかは確かめない。
 */
export async function revokeStaffRole({
  firestore,
  uid,
}: {
  firestore: Firestore;
  uid: string;
}): Promise<void> {
  await memberRef(firestore, uid).delete();
}
