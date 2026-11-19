/// 書き込みが完了するのを待つ時間。過ぎたら失敗として扱う（要件 59、技術的な決定 9）。
const writeTimeout = Duration(seconds: 15);

/// 書き込み（予約の確定・キャンセル・設定の保存）のリポジトリが投げるドメインのエラー
/// （技術的な決定 52）。
///
/// リポジトリは Firebase の例外をそのまま画面に渡さず、これに変換する
/// （`mapFirestoreWriteError`）。
sealed class WriteException implements Exception {
  const WriteException([this.cause]);

  /// 元になった例外。ログに出すために持つ。
  final Object? cause;
}

/// 枠の競合。選んだ時間が、確定の時点で他の予約で埋まっていた（要件 31）。
final class SlotConflictException extends WriteException {
  const SlotConflictException([super.cause]);
}

/// 認証の失効。ログインの期限切れやアカウントの削除など（要件 63）。
final class WriteSessionExpiredException extends WriteException {
  const WriteSessionExpiredException([super.cause]);
}

/// 通信の失敗、15 秒のタイムアウト、およびその他の失敗（要件 59・61）。
final class WriteFailedException extends WriteException {
  const WriteFailedException([super.cause]);
}
