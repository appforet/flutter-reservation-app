import { STORE_ID } from './constants.mjs';

function memberRef(firestore, uid) {
  return firestore.doc(`stores/${STORE_ID}/members/${uid}`);
}

/**
 * アカウントにスタッフの役割を付ける（メンバーのドキュメントを作る）。
 * UID の打ち間違いに気づけるよう、Auth にないアカウントには付けない。
 */
export async function grantStaffRole({ auth, firestore, uid }) {
  await auth.getUser(uid);
  await memberRef(firestore, uid).set({ role: 'staff' });
}

/**
 * アカウントからスタッフの役割を外す（メンバーのドキュメントを消す）。
 * 削除済みのアカウントのものも消せるよう、Auth にあるかは確かめない。
 */
export async function revokeStaffRole({ firestore, uid }) {
  await memberRef(firestore, uid).delete();
}
