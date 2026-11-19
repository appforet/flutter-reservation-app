import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';

FirebaseException _firestoreError(String code) =>
    FirebaseException(plugin: 'cloud_firestore', code: code);

void main() {
  group('mapFirestoreWriteError（技術的な決定 52）', () {
    test('unauthenticated と permission-denied は認証の失効', () {
      for (final code in ['unauthenticated', 'permission-denied']) {
        expect(
          mapFirestoreWriteError(_firestoreError(code)),
          isA<WriteSessionExpiredException>(),
          reason: code,
        );
      }
    });

    test('予約の作成では、permission-denied は枠の競合', () {
      expect(
        mapFirestoreWriteError(
          _firestoreError('permission-denied'),
          permissionDeniedIsConflict: true,
        ),
        isA<WriteConflictException>(),
      );
      expect(
        mapFirestoreWriteError(
          _firestoreError('unauthenticated'),
          permissionDeniedIsConflict: true,
        ),
        isA<WriteSessionExpiredException>(),
      );
    });

    test('unavailable・deadline-exceeded・タイムアウト・その他は通信の失敗', () {
      for (final error in [
        _firestoreError('unavailable'),
        _firestoreError('deadline-exceeded'),
        _firestoreError('aborted'),
        TimeoutException('15 秒'),
        StateError('その他'),
      ]) {
        expect(
          mapFirestoreWriteError(error),
          isA<WriteNetworkException>(),
          reason: '$error',
        );
      }
    });

    test('すでにドメインのエラーなら、そのまま返す', () {
      const error = WriteConflictException();
      expect(mapFirestoreWriteError(error), same(error));
    });
  });

  group('runFirestoreWrite', () {
    test('成功したら結果を返す', () async {
      expect(await runFirestoreWrite(() async => 1), 1);
    });

    test('失敗はドメインのエラーにして投げる。元の例外を cause に持つ', () async {
      final cause = _firestoreError('unavailable');
      await expectLater(
        runFirestoreWrite<void>(() async => throw cause),
        throwsA(
          isA<WriteNetworkException>().having((e) => e.cause, 'cause', cause),
        ),
      );
    });

    test('書き込みの時間切れは 15 秒（要件 59）', () {
      expect(firestoreWriteTimeout, const Duration(seconds: 15));
    });

    test('時間切れまでに終わらなければ、通信の失敗にする', () async {
      await expectLater(
        runFirestoreWrite<void>(
          () => Completer<void>().future,
          timeout: const Duration(milliseconds: 10),
        ),
        throwsA(isA<WriteNetworkException>()),
      );
    });
  });
}
