import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/auth/data/firebase_error_mapping.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';

FirebaseAuthException _auth(String code) => FirebaseAuthException(code: code);

void main() {
  group('ログインの失敗', () {
    for (final code in [
      'invalid-credential',
      'wrong-password',
      'user-not-found',
      'invalid-email',
      'missing-password',
      'user-disabled',
    ]) {
      test('$code は「メールアドレスまたはパスワードが違います」のエラーになる', () {
        expect(
          mapSignInError(_auth(code)),
          isA<InvalidCredentialException>(),
        );
      });
    }

    test('too-many-requests は、一時的なロックのエラーになる', () {
      expect(
        mapSignInError(_auth('too-many-requests')),
        isA<TooManyRequestsException>(),
      );
    });

    test('通信の失敗は、通信の失敗のエラーになる', () {
      expect(
        mapSignInError(_auth('network-request-failed')),
        isA<AuthNetworkException>(),
      );
    });
  });

  group('新規登録の失敗', () {
    test('使用済みのメールアドレスは、使用済みのエラーになる', () {
      expect(
        mapSignUpError(_auth('email-already-in-use')),
        isA<EmailAlreadyInUseException>(),
      );
    });

    test('too-many-requests は、一時的なロックのエラーになる', () {
      expect(
        mapSignUpError(_auth('too-many-requests')),
        isA<TooManyRequestsException>(),
      );
    });

    test('その他は、通信の失敗のエラーになる', () {
      expect(
        mapSignUpError(_auth('weak-password')),
        isA<AuthNetworkException>(),
      );
    });
  });

  group('ログイン中の操作の失敗（技術的な決定 52）', () {
    for (final code in [
      'user-token-expired',
      'user-not-found',
      'user-disabled',
      'invalid-user-token',
      'unauthenticated',
    ]) {
      test('$code は認証の失効になる', () {
        expect(mapSessionError(_auth(code)), isA<SessionExpiredException>());
      });
    }

    test('通信の失敗は、通信の失敗のエラーになる', () {
      expect(
        mapSessionError(_auth('network-request-failed')),
        isA<AuthNetworkException>(),
      );
    });
  });

  group('メンバーの読み込みの失敗', () {
    for (final code in ['permission-denied', 'unauthenticated']) {
      test('$code は認証の失効になる', () {
        expect(
          mapFirestoreReadError(
            FirebaseException(plugin: 'cloud_firestore', code: code),
          ),
          isA<SessionExpiredException>(),
        );
      });
    }

    for (final code in ['unavailable', 'deadline-exceeded', 'internal']) {
      test('$code は通信の失敗になる', () {
        expect(
          mapFirestoreReadError(
            FirebaseException(plugin: 'cloud_firestore', code: code),
          ),
          isA<AuthNetworkException>(),
        );
      });
    }

    test('Firebase 以外の例外も、通信の失敗になる', () {
      expect(
        mapFirestoreReadError(StateError('x')),
        isA<AuthNetworkException>(),
      );
    });
  });
}
