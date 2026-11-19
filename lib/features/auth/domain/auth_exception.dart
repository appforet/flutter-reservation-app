/// 認証とメンバーのリポジトリが投げるドメインのエラー（技術的な決定 52）。
///
/// リポジトリは Firebase の例外をそのまま画面に渡さず、これに変換する。
sealed class AuthException implements Exception {
  const AuthException([this.cause]);

  /// 元になった例外。ログに出すために持つ。
  final Object? cause;
}

/// メールアドレスまたはパスワードが違う（要件 7）。
///
/// メール列挙保護のため、パスワード違いとアカウントなしを区別しない（技術的な決定 17）。
final class InvalidCredentialException extends AuthException {
  const InvalidCredentialException([super.cause]);
}

/// 新規登録で、メールアドレスがすでに使われている（要件 7）。
final class EmailAlreadyInUseException extends AuthException {
  const EmailAlreadyInUseException([super.cause]);
}

/// 失敗が続いたため、Firebase が一時的にログインや登録を止めている。
final class TooManyRequestsException extends AuthException {
  const TooManyRequestsException([super.cause]);
}

/// 認証の失効。ログインの期限切れやアカウントの削除など（要件 63）。
final class SessionExpiredException extends AuthException {
  const SessionExpiredException([super.cause]);
}

/// 通信の失敗、およびその他の失敗。
final class AuthNetworkException extends AuthException {
  const AuthNetworkException([super.cause]);
}
