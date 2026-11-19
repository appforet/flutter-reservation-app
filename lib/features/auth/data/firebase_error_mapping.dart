import 'package:firebase_auth/firebase_auth.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';

/// メールアドレスとパスワードのログインの失敗を、ドメインのエラーに変える。
///
/// メール列挙保護がオンのため、パスワード違いとアカウントなしは `invalid-credential`
/// になる（技術的な決定 17）。古い形のコードや入力の不備も、同じ文言にまとめる（要件 7）。
AuthException mapSignInError(FirebaseAuthException error) =>
    switch (error.code) {
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' ||
      'invalid-email' ||
      'missing-password' ||
      'user-disabled' => InvalidCredentialException(error),
      'too-many-requests' => TooManyRequestsException(error),
      _ => AuthNetworkException(error),
    };

/// 新規登録の失敗を、ドメインのエラーに変える。
AuthException mapSignUpError(FirebaseAuthException error) =>
    switch (error.code) {
      'email-already-in-use' => EmailAlreadyInUseException(error),
      'too-many-requests' => TooManyRequestsException(error),
      _ => AuthNetworkException(error),
    };

/// ログイン中の操作（アカウントの確認など）の失敗を、ドメインのエラーに変える（技術的な決定 52）。
AuthException mapSessionError(FirebaseAuthException error) =>
    switch (error.code) {
      'user-token-expired' ||
      'user-not-found' ||
      'user-disabled' ||
      'invalid-user-token' ||
      'unauthenticated' => SessionExpiredException(error),
      _ => AuthNetworkException(error),
    };

/// Firestore の読み込みの失敗を、ドメインのエラーに変える（技術的な決定 52）。
AuthException mapFirestoreReadError(Object error) => switch (error) {
  FirebaseException(code: 'permission-denied' || 'unauthenticated') =>
    SessionExpiredException(error),
  _ => AuthNetworkException(error),
};
