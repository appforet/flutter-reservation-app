// ログイン画面の ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// ログインの中身は `LoginAttempt` の単体テストで確かめる。ここでは、表示する値と、
// 操作が `LoginAttempt` に届くことを確かめる。
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/random/random.dart';
import 'package:reservation_app/features/auth/application/login_attempt.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/demo_staff_account.dart';
import 'package:reservation_app/features/auth/presentation/login_view_model.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/recording_logger.dart';
import '../../../support/sequence_random.dart';

void main() {
  late FakeAuthRepository auth;
  late ProviderContainer container;

  setUp(() {
    auth = FakeAuthRepository()
      ..accounts['hanako@example.com'] = 'secret'
      ..uidsByEmail['hanako@example.com'] = 'c1';
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(auth: auth),
        randomProvider.overrideWithValue(SequenceRandom([0])),
        appLoggerProvider.overrideWithValue(RecordingLogger()),
      ],
    )..listen(loginViewModelProvider, (_, _) {});
  });

  LoginUiState state() => container.read(loginViewModelProvider);
  LoginViewModel viewModel() => container.read(loginViewModelProvider.notifier);

  test('最初は、処理中でなく、失敗もない', () {
    expect(state(), const LoginUiState());
    expect(state().busy, isFalse);
  });

  group('処理中', () {
    late Completer<void> gate;

    setUp(() => gate = auth.gate = Completer<void>());
    tearDown(() => gate.complete());

    test('「ログイン」の処理中は、そのボタンだけが進行表示で、どのボタンも押せない', () {
      unawaited(viewModel().signIn(email: 'hanako@example.com', password: 's'));

      expect(state().signingIn, isTrue);
      expect(state().tryingAsCustomer, isFalse);
      expect(state().tryingAsStaff, isFalse);
      expect(state().busy, isTrue);
    });

    test('「お客さんとして試す」の処理中', () {
      unawaited(viewModel().tryAsCustomer());

      expect(state().tryingAsCustomer, isTrue);
      expect(state().signingIn, isFalse);
      expect(state().busy, isTrue);
    });

    test('「スタッフとして試す」の処理中', () {
      unawaited(viewModel().tryAsStaff());

      expect(state().tryingAsStaff, isTrue);
      expect(state().busy, isTrue);
    });

    test('ほかの画面で始めた処理中も、どのボタンも押せない', () {
      unawaited(container.read(loginAttemptProvider.notifier).tryAsCustomer());

      expect(state().busy, isTrue);
    });

    test('処理中に二度呼んでも、認証は 1 回だけ呼ぶ', () async {
      unawaited(viewModel().tryAsStaff());
      await viewModel().tryAsStaff();
      await viewModel().signIn(email: 'hanako@example.com', password: 's');

      expect(auth.calls, hasLength(1));
    });
  });

  test('成功すると、処理中でなくなり、失敗もない', () async {
    await viewModel().signIn(email: 'hanako@example.com', password: 'secret');

    expect(auth.calls, ['signIn:hanako@example.com']);
    expect(state(), const LoginUiState());
  });

  test('「スタッフとして試す」は、デモ用スタッフアカウントでログインする', () async {
    await viewModel().tryAsStaff();

    expect(auth.calls, ['signIn:${DemoStaffAccount.email}']);
  });

  test('パスワードが違うと、入力欄の下に出す失敗になる', () async {
    await viewModel().signIn(email: 'hanako@example.com', password: 'wrong');

    expect(state().loginFailure?.error, isA<InvalidCredentialException>());
    expect(state().showsInvalidCredential, isTrue);
    expect(state().busy, isFalse);
  });

  test('お試しの失敗は、入力欄の下に出す失敗にしない', () async {
    auth.nextError = const InvalidCredentialException();

    await viewModel().tryAsCustomer();

    expect(state().loginFailure?.error, isA<InvalidCredentialException>());
    expect(state().showsInvalidCredential, isFalse);
  });
}
