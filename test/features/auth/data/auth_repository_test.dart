// 認証のリポジトリが、Firebase Auth の失敗・時間切れをドメインのエラーに変えることの
// 単体テスト。
//
// 本物の AuthRepository に、手書きの偽物の FirebaseAuth を渡す。
import 'dart:async';

import 'package:fake_async/fake_async.dart';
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

/// 操作が、テストで完了させるまで終わらない偽物の Firebase Auth。呼ばれるたびに、
/// 完了させる仕掛けを、操作ごとの一覧に足す。
class _SlowAuth extends Fake implements FirebaseAuth {
  final signIns = <Completer<UserCredential>>[];
  final creations = <Completer<UserCredential>>[];
  final anonymousSignIns = <Completer<UserCredential>>[];

  static Future<UserCredential> _next(List<Completer<UserCredential>> calls) {
    final call = Completer<UserCredential>();
    calls.add(call);
    return call.future;
  }

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) => _next(signIns);

  @override
  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) => _next(creations);

  @override
  Future<UserCredential> signInAnonymously() => _next(anonymousSignIns);
}

class _FakeUser extends Fake implements User {
  _FakeUser(this.uid, {this.saveGate});

  @override
  final String uid;

  /// 表示名の保存を止めておく仕掛け。完了させるまで、保存が終わらない。
  final Completer<void>? saveGate;

  /// 保存した表示名。
  final displayNames = <String?>[];

  @override
  Future<void> updateDisplayName(String? displayName) async {
    await saveGate?.future;
    displayNames.add(displayName);
  }
}

/// [user] でログインできたことにする。
void _succeed(Completer<UserCredential> call, User user) =>
    call.complete(_FakeCredential(user));

class _FakeCredential extends Fake implements UserCredential {
  _FakeCredential(this.user);

  @override
  final User user;
}

/// [TimeoutException] を元にした [AuthNetworkException]。
final Matcher _timedOut = isA<AuthNetworkException>().having(
  (error) => error.cause,
  'cause',
  isA<TimeoutException>(),
);

/// [future] の失敗を、終わるまで待たずに受け取る。
List<Object> _errorsOf(Future<void> future) {
  final errors = <Object>[];
  unawaited(future.catchError(errors.add));
  return errors;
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

  group('15 秒で終わらないときは、通信の失敗として投げる（#273）', () {
    // 完了を fakeAsync の中で進めるよう、偽物は fakeAsync の中で作る。
    late _SlowAuth auth;
    late AuthRepository repository;

    void start() {
      auth = _SlowAuth();
      repository = AuthRepository(auth: auth, logger: RecordingLogger());
    }

    test('メールアドレスとパスワードのログイン', () {
      fakeAsync((async) {
        start();
        final errors = _errorsOf(
          repository.signInWithEmailAndPassword(
            email: 'hanako@example.com',
            password: 'password',
          ),
        );

        async.elapse(const Duration(milliseconds: 14999));
        expect(errors, isEmpty);
        async.elapse(const Duration(milliseconds: 1));
        expect(errors, [_timedOut]);
      });
    });

    test('新規登録。時間切れのあとで作れたら、作ったアカウントを知らせ、それまで待たせる', () {
      fakeAsync((async) {
        start();
        final created = <String>[];
        final errors = _errorsOf(
          repository.signUp(
            email: 'hanako@example.com',
            password: 'password',
            onCreated: created.add,
          ),
        );
        async.elapse(const Duration(seconds: 15));
        expect(errors, [_timedOut]);
        expect(created, isEmpty);

        var setupDone = false;
        unawaited(
          repository
              .waitForAccountSetup('user-1')
              .then((_) => setupDone = true),
        );
        async.flushMicrotasks();
        expect(setupDone, isFalse);

        _succeed(auth.creations.single, _FakeUser('user-1'));
        async.flushMicrotasks();
        expect(created, ['user-1']);
        expect(setupDone, isTrue);
      });
    });

    test('お試し。時間切れのあとでログインできたら、表示名を保存する', () {
      fakeAsync((async) {
        start();
        final errors = _errorsOf(
          repository.signInAnonymously(displayName: 'ゲスト-AAAA'),
        );
        async.elapse(const Duration(seconds: 15));
        expect(errors, [_timedOut]);

        final user = _FakeUser('anon-1');
        _succeed(auth.anonymousSignIns.single, user);
        async.flushMicrotasks();
        expect(user.displayNames, ['ゲスト-AAAA']);
      });
    });

    test('お試し。時間切れは、ログインできるまでで、表示名の保存は待たない', () {
      fakeAsync((async) {
        start();
        var finished = false;
        final errors = _errorsOf(
          repository
              .signInAnonymously(displayName: 'ゲスト-AAAA')
              .then((_) => finished = true),
        );
        async.elapse(const Duration(seconds: 14));
        final save = Completer<void>();
        final user = _FakeUser('anon-1', saveGate: save);
        _succeed(auth.anonymousSignIns.single, user);
        async.flushMicrotasks();
        expect(finished, isTrue);

        var setupDone = false;
        unawaited(
          repository
              .waitForAccountSetup('anon-1')
              .then((_) => setupDone = true),
        );
        async.elapse(const Duration(seconds: 10));
        expect(errors, isEmpty);
        expect(setupDone, isFalse);

        save.complete();
        async.flushMicrotasks();
        expect(user.displayNames, ['ゲスト-AAAA']);
        expect(setupDone, isTrue);
      });
    });
  });

  group('作っている途中のアカウントの処理は、uid ごとに待つ（#273）', () {
    // 時間切れのあとに押し直すと、お試しの処理が同時に 2 つ走る。
    late _SlowAuth auth;
    late AuthRepository repository;

    /// 1 つ目のお試しが時間切れになり、押し直した 2 つ目が走っているところまで進める。
    void start(FakeAsync async) {
      auth = _SlowAuth();
      repository = AuthRepository(auth: auth, logger: RecordingLogger());
      _errorsOf(repository.signInAnonymously(displayName: 'ゲスト-AAAA'));
      async.elapse(const Duration(seconds: 15));
      _errorsOf(repository.signInAnonymously(displayName: 'ゲスト-BBBB'));
    }

    test('押し直したほうが先に終わっても、遅れてログインしたほうの表示名の保存を待つ', () {
      fakeAsync((async) {
        start(async);
        _succeed(auth.anonymousSignIns[1], _FakeUser('anon-2'));
        async.flushMicrotasks();

        final save = Completer<void>();
        _succeed(
          auth.anonymousSignIns[0],
          _FakeUser('anon-1', saveGate: save),
        );
        var setupDone = false;
        unawaited(
          repository
              .waitForAccountSetup('anon-1')
              .then((_) => setupDone = true),
        );
        async.flushMicrotasks();
        expect(setupDone, isFalse);

        save.complete();
        async.flushMicrotasks();
        expect(setupDone, isTrue);
      });
    });

    test('押し直したほうの失敗のあとでも、遅れてログインしたほうを待つ', () {
      fakeAsync((async) {
        start(async);
        auth.anonymousSignIns[1].completeError(
          FirebaseAuthException(code: 'network-request-failed'),
        );
        async.flushMicrotasks();

        final save = Completer<void>();
        _succeed(
          auth.anonymousSignIns[0],
          _FakeUser('anon-1', saveGate: save),
        );
        var setupDone = false;
        unawaited(
          repository
              .waitForAccountSetup('anon-1')
              .then((_) => setupDone = true),
        );
        async.flushMicrotasks();
        expect(setupDone, isFalse);

        save.complete();
        async.flushMicrotasks();
        expect(setupDone, isTrue);
      });
    });

    test('遅れてログインしたほうは、まだ終わらない押し直しを待たない', () {
      fakeAsync((async) {
        start(async);
        _succeed(auth.anonymousSignIns[0], _FakeUser('anon-1'));
        var setupDone = false;
        unawaited(
          repository
              .waitForAccountSetup('anon-1')
              .then((_) => setupDone = true),
        );
        async.flushMicrotasks();

        expect(setupDone, isTrue);
      });
    });

    test('ログイン状態が先に流れたときは、どの処理のアカウントか分かるまで待つ', () {
      fakeAsync((async) {
        start(async);
        var setupDone = false;
        unawaited(
          repository
              .waitForAccountSetup('anon-2')
              .then((_) => setupDone = true),
        );
        async.flushMicrotasks();
        expect(setupDone, isFalse);

        // 1 つ目は別のアカウントだったので、まだ待つ。
        _succeed(auth.anonymousSignIns[0], _FakeUser('anon-1'));
        async.flushMicrotasks();
        expect(setupDone, isFalse);

        _succeed(auth.anonymousSignIns[1], _FakeUser('anon-2'));
        async.flushMicrotasks();
        expect(setupDone, isTrue);
      });
    });
  });
}
