/** Firestore の「見つからない」のエラーコード（gRPC の NOT_FOUND）。 */
export const NOT_FOUND = 5;
/** Firestore の「すでに存在する」のエラーコード（gRPC の ALREADY_EXISTS）。 */
export const ALREADY_EXISTS = 6;

/**
 * Admin SDK のエラーで、`code` が指定した値のものかどうか。
 * Firestore は数値（gRPC のコード）、Auth は `auth/user-not-found` のような文字列を入れる。
 */
export function hasCode(error: unknown, code: string | number): boolean {
  return error instanceof Error && 'code' in error && error.code === code;
}
