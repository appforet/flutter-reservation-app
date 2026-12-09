// アカウント登録の処理中（#223）の単体テスト。
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/auth/application/signup_attempt.dart';

void main() {
  late ProviderContainer container;

  setUp(() => container = ProviderContainer.test());

  SignupAttempt attempt() => container.read(signupAttemptProvider.notifier);

  test('処理の間だけ処理中で、結果を返す', () async {
    final subscription = container.listen(signupAttemptProvider, (_, _) {});
    final gate = Completer<void>();

    final running = attempt().run(() async {
      await gate.future;
      return 'done';
    });

    expect(subscription.read(), isTrue);
    gate.complete();
    expect(await running, 'done');
    expect(subscription.read(), isFalse);
  });

  test('処理中は、ほかの処理をせず null を返す', () async {
    final subscription = container.listen(signupAttemptProvider, (_, _) {});
    final gate = Completer<void>();
    final first = attempt().run(() => gate.future.then((_) => 1));
    var called = false;

    final second = await attempt().run(() async {
      called = true;
      return 2;
    });

    expect(second, isNull);
    expect(called, isFalse);
    gate.complete();
    expect(await first, 1);
    subscription.close();
  });

  test('読んでいる画面が閉じても、処理中は破棄せず、開き直すと処理中のまま', () async {
    final first = container.listen(signupAttemptProvider, (_, _) {});
    final gate = Completer<void>();
    final running = attempt().run(() => gate.future.then((_) => 1));

    first.close();
    await Future<void>.delayed(Duration.zero);
    expect(container.exists(signupAttemptProvider), isTrue);
    final reopened = container.listen(signupAttemptProvider, (_, _) {});
    expect(reopened.read(), isTrue);

    gate.complete();
    await running;
    expect(reopened.read(), isFalse);
  });

  test('想定外のエラーでも、処理中を戻し、エラーはそのまま投げる', () async {
    final subscription = container.listen(signupAttemptProvider, (_, _) {});

    await expectLater(
      attempt().run<int>(() async => throw StateError('想定外')),
      throwsStateError,
    );

    expect(subscription.read(), isFalse);
  });

  test('終わったあと、読んでいるものがなければ破棄する', () async {
    final subscription = container.listen(signupAttemptProvider, (_, _) {});
    final gate = Completer<void>();
    final running = attempt().run(() => gate.future.then((_) => 1));
    subscription.close();

    gate.complete();
    await running;
    await Future<void>.delayed(Duration.zero);

    expect(container.exists(signupAttemptProvider), isFalse);
  });
}
