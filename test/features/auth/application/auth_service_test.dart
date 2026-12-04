import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/recording_logger.dart';

const _customer = AuthUser(uid: 'c1', isAnonymous: false);

/// [auth] と記録の偽物で、サービスを動かす。
ProviderContainer _container(FakeAuthRepository auth, RecordingLogger logger) =>
    ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(auth: auth),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );

void main() {
  test('認証の失効のあとのログアウトで、認証のリポジトリからログアウトする', () async {
    final auth = FakeAuthRepository(
      signedInUser: const AuthUser(uid: 'c1', isAnonymous: false),
    );
    final container = ProviderContainer.test(
      overrides: fakeRepositoryOverrides(auth: auth),
    );

    await container.read(authServiceProvider).signOutAfterSessionExpired();

    expect(auth.calls, ['signOut']);
    expect(auth.currentUser, isNull);
  });

  group('ログアウトの確認の本文に使う、匿名かどうか', () {
    test('メールアドレスのアカウントは、匿名ではない', () {
      final container = _container(
        FakeAuthRepository(signedInUser: _customer),
        RecordingLogger(),
      );

      expect(container.read(authServiceProvider).isAnonymousOrUnknown, isFalse);
    });

    test('匿名のアカウントは、匿名', () {
      final container = _container(
        FakeAuthRepository(
          signedInUser: const AuthUser(uid: 'a1', isAnonymous: true),
        ),
        RecordingLogger(),
      );

      expect(container.read(authServiceProvider).isAnonymousOrUnknown, isTrue);
    });

    test('ログイン状態を戻している途中など、分からないときは、匿名とする', () {
      final container = _container(
        FakeAuthRepository(signedInUser: _customer)
          ..restoring = Completer<void>(),
        RecordingLogger(),
      );

      expect(container.read(authServiceProvider).isAnonymousOrUnknown, isTrue);
    });
  });

  group('ログアウト', () {
    test('成功すると、ログアウトして true を返す', () async {
      final auth = FakeAuthRepository(signedInUser: _customer);
      final logger = RecordingLogger();
      final container = _container(auth, logger);

      final signedOut = await container.read(authServiceProvider).logout();

      expect(signedOut, isTrue);
      expect(auth.calls, ['signOut']);
      expect(auth.currentUser, isNull);
      expect(logger.errors, isEmpty);
    });

    test('失敗すると、失敗を記録して false を返す（投げない）', () async {
      final auth = FakeAuthRepository(signedInUser: _customer)
        ..signOutError = const AuthNetworkException();
      final logger = RecordingLogger();
      final container = _container(auth, logger);

      final signedOut = await container.read(authServiceProvider).logout();

      expect(signedOut, isFalse);
      expect(logger.errors, ['ログアウトできませんでした']);
      expect(auth.currentUser, _customer);
    });

    test('ログイン状態の購読が失敗で終わっていれば、読み直してログアウトの状態にする', () async {
      final auth = FakeAuthRepository(signedInUser: _customer)
        ..watchUserError = const AuthNetworkException();
      final container = _container(auth, RecordingLogger())
        ..listen(authUserProvider, (_, _) {});
      await expectLater(
        container.read(authUserProvider.future),
        throwsA(isA<AuthNetworkException>()),
      );
      // 失敗した購読は、もう何も流さない。読み直せば、いまの状態が届く。
      auth.watchUserError = null;

      await container.read(authServiceProvider).logout();

      expect(await container.read(authUserProvider.future), isNull);
    });

    test('ログイン状態の購読が続いていれば、読み直さない', () async {
      final auth = FakeAuthRepository(signedInUser: _customer);
      final container = _container(auth, RecordingLogger());
      final states = <AsyncValue<AuthUser?>>[];
      container.listen(authUserProvider, (_, next) => states.add(next));
      await container.read(authUserProvider.future);

      await container.read(authServiceProvider).logout();
      await Future<void>.delayed(Duration.zero);

      expect(states.any((state) => state.isLoading), isFalse);
      expect(container.read(authUserProvider).value, isNull);
    });
  });
}
