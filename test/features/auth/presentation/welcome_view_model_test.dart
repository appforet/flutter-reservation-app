// ようこその ViewModel の単体テスト（#202 テストの方針 1・2）。
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/application/login_attempt.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/presentation/welcome_view_model.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/recording_logger.dart';

void main() {
  late FakeAuthRepository auth;
  late ProviderContainer container;

  setUp(() {
    auth = FakeAuthRepository();
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(auth: auth),
        appLoggerProvider.overrideWithValue(RecordingLogger()),
      ],
    )..listen(welcomeViewModelProvider, (_, _) {});
  });

  WelcomeUiState state() => container.read(welcomeViewModelProvider);

  test('最初は、ログインの失敗がない', () {
    expect(state().loginFailure?.error, isNull);
  });

  test('ほかの画面（ログイン・アカウント登録）で始めた操作の失敗を持つ', () async {
    auth.nextError = const AuthNetworkException();

    // ログイン画面で始め、処理中に戻った（ようこその ViewModel だけが残っている）。
    await container.read(loginAttemptProvider.notifier).tryAsCustomer();

    expect(state().loginFailure?.error, isA<AuthNetworkException>());
  });

  test('次の操作を始めると、前の失敗は消える', () async {
    auth.nextError = const AuthNetworkException();
    await container.read(loginAttemptProvider.notifier).tryAsStaff();
    final gate = auth.gate = Completer<void>();

    final retrying = container.read(loginAttemptProvider.notifier).tryAsStaff();

    expect(state().loginFailure?.error, isNull);
    gate.complete();
    await retrying;
  });
}
