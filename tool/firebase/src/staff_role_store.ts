import type { Auth } from 'firebase-admin/auth';
import type { DocumentReference, Firestore } from 'firebase-admin/firestore';

import { STORE_ID } from './constants.ts';

/** Firebase Auth の UID の長さの上限。 */
const MAX_UID_LENGTH = 128;
/** Firestore の「見つからない」のエラーコード（gRPC の NOT_FOUND）。 */
const NOT_FOUND = 5;

function memberRef(firestore: Firestore, uid: string): DocumentReference {
  // UID をパスに埋め込むので、別のドキュメントを指す値（`/` を含むなど）を先に止める。
  const isValidDocumentId =
    uid.length > 0 &&
    uid.length <= MAX_UID_LENGTH &&
    !uid.includes('/') &&
    uid !== '.' &&
    uid !== '..' &&
    !/^__.*__$/.test(uid);
  if (!isValidDocumentId) {
    throw new Error(`UID として使えない値です: ${JSON.stringify(uid)}`);
  }
  return firestore.collection(`stores/${STORE_ID}/members`).doc(uid);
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
  const member = memberRef(firestore, uid);
  await auth.getUser(uid);
  await member.set({ role: 'staff' });
}

/**
 * アカウントからスタッフの役割を外す（メンバーのドキュメントを消す）。
 * 削除済みのアカウントのものも消せるよう、Auth にあるかは確かめない。
 * UID の打ち間違いに気づけるよう、役割が付いていないアカウントはエラーにする。
 */
export async function revokeStaffRole({
  firestore,
  uid,
}: {
  firestore: Firestore;
  uid: string;
}): Promise<void> {
  const member = memberRef(firestore, uid);
  try {
    await member.delete({ exists: true });
  } catch (error) {
    if (error instanceof Error && 'code' in error && error.code === NOT_FOUND) {
      throw new Error(
        `アカウント ${uid} には、スタッフの役割が付いていません（UID を確かめてください）。`,
      );
    }
    throw error;
  }
}
