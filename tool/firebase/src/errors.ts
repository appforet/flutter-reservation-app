/**
 * Admin SDK のエラーで、`code` が指定した値のものかどうか。
 * Firestore は数値（gRPC のコード。`firebase-admin/firestore` の `GrpcStatus`）、
 * Auth は `auth/user-not-found` のような文字列を入れる。
 */
export function hasCode(error: unknown, code: string | number): boolean {
  return error instanceof Error && 'code' in error && error.code === code;
}
