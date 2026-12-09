// 認証のリポジトリが、Firebase Auth の失敗をドメインのエラーに変えることの単体テスト。
//
// 本物の AuthRepository に、手書きの偽物の FirebaseAuth を渡す。
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';

import '../../../support/recording_logger.dart';

/// どの操作でも [error] を投げる偽物の Firebase Auth。
class _ThrowingAuth extends Fake implements FirebaseAuth {
  _ThrowingAuth(this.error);

  final Exception error;

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async => throw error;

  @override
  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) async => throw error;

  @override
  Future<UserCredential> signInAnonymously() async => throw error;
}

AuthRepository _repository(Exception error) =>
    AuthRepository(auth: _ThrowingAuth(error), logger: RecordingLogger());

/// [cause] を元にした [AuthNetworkException]。
Matcher _networkErrorFrom(Object cause) => isA<AuthNetworkException>().having(
  (error) => error.cause,
  'cause',
  same(cause),
);

void main() {
  group('FirebaseAuthException ではないエラー（#222）は、通信の失敗として投げる', () {
    final platformError = PlatformException(code: 'unknown');

    test('メールアドレスとパスワードのログイン', () async {
      await expectLater(
        _repository(platformError).signInWithEmailAndPassword(
          email: 'hanako@example.com',
          password: 'password',
        ),
        throwsA(_networkErrorFrom(platformError)),
      );
    });

    test('新規登録。作れていないので、作ったアカウントを知らせない', () async {
      final created = <String>[];

      await expectLater(
        _repository(platformError).signUp(
          email: 'hanako@example.com',
          password: 'password',
          onCreated: created.add,
        ),
        throwsA(_networkErrorFrom(platformError)),
      );
      expect(created, isEmpty);
    });

    test('お試し（匿名のログイン）', () async {
      await expectLater(
        _repository(
          platformError,
        ).signInAnonymously(displayName: 'ゲスト-AAAA'),
        throwsA(_networkErrorFrom(platformError)),
      );
    });
  });

  test('FirebaseAuthException は、今までどおり操作ごとの変換で変える', () async {
    final error = FirebaseAuthException(code: 'email-already-in-use');

    await expectLater(
      _repository(error).signUp(
        email: 'hanako@example.com',
        password: 'password',
        onCreated: (_) {},
      ),
      throwsA(isA<EmailAlreadyInUseException>()),
    );
  });
}
