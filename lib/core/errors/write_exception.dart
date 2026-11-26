/// 書き込み（予約の確定・キャンセル・設定の保存）のリポジトリが投げるドメインのエラー（技術的な決定 52）。
///
/// リポジトリは Firebase の例外をそのまま画面に渡さず、これに変換する。
/// 画面の動きは、種類ごとに次のとおりにする。
///
/// - [WriteConflictException]: 枠の競合（要件 31）
/// - [WriteSessionExpiredException]: 認証の失効。D-11 を出してログアウトし、ログイン画面に移す（要件 63）
/// - [WriteNetworkException]: 通信の失敗。画面下部に失敗を出す（要件 59）
sealed class WriteException implements Exception {
  const WriteException([this.cause]);

  /// 元になった例外。ログに出すために持つ。
  final Object? cause;
}

/// 枠の競合。トランザクションの中で占有の記録がすでに存在した、または予約の作成が
/// `permission-denied` で拒否された。
final class WriteConflictException extends WriteException {
  const WriteConflictException([super.cause]);
}

/// 認証の失効。`unauthenticated` や、予約の作成以外での `permission-denied` など。
final class WriteSessionExpiredException extends WriteException {
  const WriteSessionExpiredException([super.cause]);
}

/// 通信の失敗（`unavailable`、`deadline-exceeded`、15 秒のタイムアウト）と、その他の失敗。
final class WriteNetworkException extends WriteException {
  const WriteNetworkException([super.cause]);
}
