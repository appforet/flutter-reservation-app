import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write_error.dart';

FirebaseException _firestore(String code) =>
    FirebaseException(plugin: 'cloud_firestore', code: code);

void main() {
  group('書き込みの失敗の変換（技術的な決定 52）', () {
    test('予約の作成での permission-denied は、枠の競合になる', () {
      expect(
        mapFirestoreWriteError(
          _firestore('permission-denied'),
          permissionDeniedIsConflict: true,
        ),
        isA<SlotConflictException>(),
      );
    });

    test('予約の作成以外での permission-denied は、認証の失効になる', () {
      expect(
        mapFirestoreWriteError(_firestore('permission-denied')),
        isA<WriteSessionExpiredException>(),
      );
    });

    for (final code in [
      'unauthenticated',
      'user-token-expired',
      'user-not-found',
    ]) {
      test('$code は、予約の作成でも認証の失効になる', () {
        expect(
          mapFirestoreWriteError(
            _firestore(code),
            permissionDeniedIsConflict: true,
          ),
          isA<WriteSessionExpiredException>(),
        );
      });
    }

    test('Firebase Auth のトークンの期限切れは、認証の失効になる', () {
      expect(
        mapFirestoreWriteError(
          FirebaseAuthException(code: 'user-token-expired'),
        ),
        isA<WriteSessionExpiredException>(),
      );
    });

    for (final code in [
      'unavailable',
      'deadline-exceeded',
      'aborted',
      'internal',
    ]) {
      test('$code は、通信の失敗になる', () {
        expect(
          mapFirestoreWriteError(_firestore(code)),
          isA<WriteFailedException>(),
        );
      });
    }

    test('タイムアウトと、その他の例外は、通信の失敗になる', () {
      expect(
        mapFirestoreWriteError(TimeoutException('15 秒')),
        isA<WriteFailedException>(),
      );
      expect(
        mapFirestoreWriteError(StateError('想定外')),
        isA<WriteFailedException>(),
      );
    });

    test('すでにドメインのエラーなら、そのまま返す', () {
      const conflict = SlotConflictException();
      expect(mapFirestoreWriteError(conflict), same(conflict));
    });
  });
}
