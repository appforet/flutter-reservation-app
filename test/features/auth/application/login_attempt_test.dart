// ログインの状態（ようこそ・ログイン・アカウント登録の 3 画面が共有する）の単体テスト
// （#202 要件 21）。
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/random/random.dart';
import 'package:reservation_app/features/auth/application/login_attempt.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/demo_staff_account.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/recording_logger.dart';
import '../../../support/sequence_random.dart';

class _Subject {
  _Subject() {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(auth: auth),
        randomProvider.overrideWithValue(SequenceRandom([0, 1, 2, 3])),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
    // 画面が開いている間と同じく、購読を続ける（自動で破棄されないように）。
    subscription = container.listen(loginAttemptProvider, (_, _) {});
  }

  final auth = FakeAuthRepository()
    ..accounts['hanako@example.com'] = 'secret'
    ..uidsByEmail['hanako@example.com'] = 'c1';
  final logger = RecordingLogger();
  late final ProviderContainer container;
  late final ProviderSubscription<LoginAttemptState> subscription;

  LoginAttemptState get state => container.read(loginAttemptProvider);

  LoginAttempt get attempt => container.read(loginAttemptProvider.notifier);
}

void main() {
  test('最初は、処理中の操作も失敗もない', () {
    final subject = _Subject();

    expect(subject.state.running, isNull);
    expect(subject.state.failedAction, isNull);
    expect(subject.state.error, isNull);
  });

  group('メールアドレスでログインする', () {
    test('成功すると、前後の空白を除いたメールアドレスでログインし、状態を空に戻す', () async {
      final subject = _Subject();

      await subject.attempt.signIn(
        email: ' hanako@example.com ',
        password: 'secret',
      );

      expect(subject.auth.calls, ['signIn:hanako@example.com']);
      expect(subject.auth.currentUser?.email, 'hanako@example.com');
      expect(subject.state.running, isNull);
      expect(subject.state.error, isNull);
    });

    test('処理中は、処理中の操作がメールアドレスのログインになる', () async {
      final subject = _Subject();
      final gate = subject.auth.gate = Completer<void>();

      final signingIn = subject.attempt.signIn(
        email: 'hanako@example.com',
        password: 'secret',
      );

      expect(subject.state.running, LoginAction.email);
      gate.complete();
      await signingIn;
      expect(subject.state.running, isNull);
    });

    test('パスワードが違うと、失敗を持ち、入力欄の下に出す失敗になり、記録する', () async {
      final subject = _Subject();

      await subject.attempt.signIn(
        email: 'hanako@example.com',
        password: 'wrong',
      );

      expect(subject.state.running, isNull);
      expect(subject.state.failedAction, LoginAction.email);
      expect(subject.state.error, isA<InvalidCredentialException>());
      expect(subject.state.showsInvalidCredential, isTrue);
      expect(subject.logger.errors, hasLength(1));
    });

    test('空の入力は、送らずに「違います」にする', () async {
      final subject = _Subject();

      await subject.attempt.signIn(email: ' ', password: 'secret');

      expect(subject.auth.calls, isEmpty);
      expect(subject.state.showsInvalidCredential, isTrue);
    });

    test('ほかの失敗は、入力欄の下に出す失敗にしない', () async {
      final subject = _Subject();
      subject.auth.nextError = const TooManyRequestsException();

      await subject.attempt.signIn(
        email: 'hanako@example.com',
        password: 'secret',
      );

      expect(subject.state.error, isA<TooManyRequestsException>());
      expect(subject.state.showsInvalidCredential, isFalse);
    });
  });

  group('お客さんとして試す', () {
    test('成功すると、ゲストのお名前を付けた匿名のアカウントでログインする', () async {
      final subject = _Subject();

      await subject.attempt.tryAsCustomer();

      expect(subject.auth.calls.single, startsWith('signInAnonymously:ゲスト-'));
      expect(subject.auth.currentUser?.isAnonymous, isTrue);
      expect(subject.state.running, isNull);
      expect(subject.state.error, isNull);
    });

    test('失敗すると、失敗した操作と失敗を持ち、記録する', () async {
      final subject = _Subject();
      subject.auth.nextError = const AuthNetworkException();

      await subject.attempt.tryAsCustomer();

      expect(subject.state.running, isNull);
      expect(subject.state.failedAction, LoginAction.tryAsCustomer);
      expect(subject.state.error, isA<AuthNetworkException>());
      expect(subject.state.showsInvalidCredential, isFalse);
      expect(subject.logger.errors, hasLength(1));
    });
  });

  group('スタッフとして試す', () {
    test('成功すると、デモ用スタッフアカウントでログインする', () async {
      final subject = _Subject();

      await subject.attempt.tryAsStaff();

      expect(subject.auth.calls, ['signIn:${DemoStaffAccount.email}']);
      expect(subject.auth.currentUser?.uid, 'demo-staff');
      expect(subject.state.running, isNull);
    });

    test('失敗すると、失敗した操作と失敗を持ち、記録する', () async {
      final subject = _Subject();
      subject.auth.nextError = const AuthNetworkException();

      await subject.attempt.tryAsStaff();

      expect(subject.state.failedAction, LoginAction.tryAsStaff);
      expect(subject.state.error, isA<AuthNetworkException>());
      expect(subject.logger.errors, hasLength(1));
    });
  });

  test('処理中にどの操作を呼んでも、認証は 1 回だけ呼ぶ', () async {
    final subject = _Subject();
    final gate = subject.auth.gate = Completer<void>();

    final first = subject.attempt.tryAsCustomer();
    await subject.attempt.tryAsCustomer();
    await subject.attempt.tryAsStaff();
    await subject.attempt.signIn(
      email: 'hanako@example.com',
      password: 'secret',
    );

    expect(subject.auth.calls, hasLength(1));
    expect(subject.state.running, LoginAction.tryAsCustomer);
    gate.complete();
    await first;
  });

  test('同じ例外で続けて失敗しても、失敗するたびに新しい失敗になる', () async {
    final subject = _Subject();
    subject.auth.nextError = const AuthNetworkException();
    await subject.attempt.tryAsStaff();
    final first = subject.state.failure;

    subject.auth.nextError = const AuthNetworkException();
    await subject.attempt.tryAsStaff();

    expect(subject.state.failure, isNotNull);
    expect(subject.state.failure, isNot(same(first)));
    expect(subject.state.error, same(first!.error));
  });

  test('処理中に読む ViewModel がなくなって破棄されても、投げずに失敗を記録する', () async {
    final subject = _Subject();
    final gate = subject.auth.gate = Completer<void>();
    subject.auth.nextError = const AuthNetworkException();

    final trying = subject.attempt.tryAsCustomer();
    subject.subscription.close();
    await Future<void>.delayed(Duration.zero);
    expect(subject.container.exists(loginAttemptProvider), isFalse);
    gate.complete();

    await expectLater(trying, completes);
    expect(subject.logger.errors, ['ログインできませんでした']);
  });

  test('前の失敗は、次の操作を始めると消える', () async {
    final subject = _Subject();
    subject.auth.nextError = const AuthNetworkException();
    await subject.attempt.tryAsStaff();
    final gate = subject.auth.gate = Completer<void>();

    final retrying = subject.attempt.tryAsStaff();

    expect(subject.state.error, isNull);
    expect(subject.state.failedAction, isNull);
    gate.complete();
    await retrying;
  });
}
