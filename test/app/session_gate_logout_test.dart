import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';
import 'package:reservation_app/features/auth/presentation/welcome_page.dart';

import '../support/app_harness.dart';
import '../support/fake_auth_repository.dart';

const _customer = AuthUser(uid: 'c1', isAnonymous: false);
const _anonymous = AuthUser(uid: 'a1', isAnonymous: true);

Finder get _confirm => find.byType(LogoutDialog);
Finder get _emailNote => find.text('次回はメールアドレスとパスワードでログインします。');
Finder get _anonymousNote => find.text('ログアウトすると、このデモで入れた予約は見られなくなります');
Finder get _failed => find.text('読み込めませんでした');

/// [user] でログインし、役割の読み込みに失敗した画面を出す。
Future<AppHarness> _pumpFailed(WidgetTester tester, AuthUser user) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: user),
  );
  app.members.emitError(user.uid, const AuthNetworkException());
  await tester.pumpAndSettle();
  expect(_failed, findsOneWidget);
  return app;
}

void main() {
  testWidgets('役割の読み込みに失敗した画面に、再試行と並んで「ログアウト」を出す', (tester) async {
    await _pumpFailed(tester, _customer);

    expect(find.byKey(SessionGateKeys.retry), findsOneWidget);
    expect(find.byKey(SessionGateKeys.logout), findsOneWidget);
    expect(find.text('ログアウト'), findsOneWidget);
  });

  testWidgets('メールアドレスのお客さんにも確認を出し、「ログアウト」でログアウトしてようこそに移る', (
    tester,
  ) async {
    final app = await _pumpFailed(
      tester,
      const AuthUser(uid: 'c1', isAnonymous: false, email: 'c@example.com'),
    );

    await app.tap(SessionGateKeys.logout);
    expect(_confirm, findsOneWidget);
    expect(find.text('ログアウトしますか？'), findsOneWidget);
    expect(_emailNote, findsOneWidget);
    expect(_anonymousNote, findsNothing);
    expect(app.auth.calls, isNot(contains('signOut')));

    await app.tap(LogoutDialog.confirmKey);

    expect(_confirm, findsNothing);
    expect(app.auth.calls.last, 'signOut');
    expect(app.location, '/welcome');
    expect(find.byType(WelcomePage), findsOneWidget);
  });

  testWidgets('メールアドレスのお客さんが確認で「戻る」を選ぶと、ログアウトせず、失敗の画面のままになる', (
    tester,
  ) async {
    final app = await _pumpFailed(tester, _customer);

    await app.tap(SessionGateKeys.logout);
    await app.tap(LogoutDialog.cancelKey);

    expect(_confirm, findsNothing);
    expect(app.auth.calls, isNot(contains('signOut')));
    expect(_failed, findsOneWidget);
  });

  // 失敗の画面では役割を読めていないが、スタッフも匿名でないので、メールアドレスの本文。
  testWidgets('スタッフのアカウントにも、メールアドレスの本文で確認を出してからログアウトする', (
    tester,
  ) async {
    final app = await _pumpFailed(
      tester,
      const AuthUser(uid: 'demo-staff', isAnonymous: false),
    );

    await app.tap(SessionGateKeys.logout);
    expect(_emailNote, findsOneWidget);
    await app.tap(LogoutDialog.confirmKey);

    expect(_confirm, findsNothing);
    expect(app.auth.calls.last, 'signOut');
    expect(app.location, '/welcome');
  });

  group('匿名アカウントのお客さん', () {
    testWidgets('確認を出し、「ログアウト」でログアウトしてようこそに移る', (tester) async {
      final app = await _pumpFailed(tester, _anonymous);

      await app.tap(SessionGateKeys.logout);
      expect(_confirm, findsOneWidget);
      expect(_anonymousNote, findsOneWidget);
      expect(_emailNote, findsNothing);
      expect(app.auth.calls, isNot(contains('signOut')));

      await app.tap(LogoutDialog.confirmKey);

      expect(app.auth.calls.last, 'signOut');
      expect(app.location, '/welcome');
      expect(find.byType(WelcomePage), findsOneWidget);
    });

    testWidgets('確認で「戻る」を選ぶと、ログアウトせず、失敗の画面のままになる', (tester) async {
      final app = await _pumpFailed(tester, _anonymous);

      await app.tap(SessionGateKeys.logout);
      await app.tap(LogoutDialog.cancelKey);

      expect(_confirm, findsNothing);
      expect(app.auth.calls, isNot(contains('signOut')));
      expect(_failed, findsOneWidget);
      expect(find.byKey(SessionGateKeys.retry), findsOneWidget);
    });

    testWidgets('確認を出しているときに端末の戻るを押すと、確認だけを閉じる', (tester) async {
      final app = await _pumpFailed(tester, _anonymous);
      await app.tap(SessionGateKeys.logout);

      final handled = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(handled, isTrue);
      expect(_confirm, findsNothing);
      expect(app.auth.calls, isNot(contains('signOut')));
      expect(_failed, findsOneWidget);
    });
  });

  testWidgets('確認を出していないときの端末の戻るは、失敗の画面では受け取らない', (tester) async {
    await _pumpFailed(tester, _customer);

    expect(await tester.binding.handlePopRoute(), isFalse);
  });

  testWidgets('匿名かどうか分からないときは、念のため匿名のアカウントの本文で確認を出す', (tester) async {
    // Web で保存したログイン状態を戻している途中に、ログイン状態の読み込みに失敗した。
    final auth = FakeAuthRepository(signedInUser: _anonymous)
      ..watchUserError = const AuthNetworkException()
      ..restoring = Completer<void>();
    final app = await AppHarness.pump(tester, auth: auth);
    expect(_failed, findsOneWidget);

    await app.tap(SessionGateKeys.logout);

    expect(_confirm, findsOneWidget);
    expect(_anonymousNote, findsOneWidget);
    expect(app.auth.calls, isNot(contains('signOut')));
  });

  testWidgets('ログイン状態の読み込みに失敗した画面からも、ログアウトしてようこそに移る', (tester) async {
    final auth = FakeAuthRepository(signedInUser: _customer)
      ..watchUserError = const AuthNetworkException();
    final app = await AppHarness.pump(tester, auth: auth);
    expect(_failed, findsOneWidget);
    // 失敗したログイン状態の購読は、もう何も流さない。読み直せば、いまの状態が届く。
    auth.watchUserError = null;

    await app.tap(SessionGateKeys.logout);
    await app.tap(LogoutDialog.confirmKey);

    expect(app.auth.calls.last, 'signOut');
    expect(app.location, '/welcome');
    expect(find.byType(WelcomePage), findsOneWidget);
  });

  testWidgets('ログアウトの途中は「ログアウト」を押せず、2 回ログアウトしない', (tester) async {
    final app = await _pumpFailed(tester, _customer);
    final gate = app.auth.signOutGate = Completer<void>();

    await app.tap(SessionGateKeys.logout);
    await tester.tap(find.byKey(LogoutDialog.confirmKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(SessionGateKeys.logout), warnIfMissed: false);
    await tester.pump();

    expect(app.auth.calls.where((call) => call == 'signOut'), hasLength(1));
    final button = tester.widget<TextButton>(
      find.byKey(SessionGateKeys.logout),
    );
    expect(button.onPressed, isNull);

    gate.complete();
    await tester.pumpAndSettle();
    expect(app.location, '/welcome');
  });

  testWidgets('ログアウトに失敗したときは、エラーを記録して失敗の画面のままになる', (tester) async {
    final app = await _pumpFailed(tester, _customer);
    app.auth.signOutError = const AuthNetworkException();

    await app.tap(SessionGateKeys.logout);
    await app.tap(LogoutDialog.confirmKey);

    expect(app.auth.calls.last, 'signOut');
    expect(app.logger.errors.last, 'ログアウトできませんでした');
    expect(_failed, findsOneWidget);
    // 失敗したあとは、もう一度押せる。
    expect(
      tester.widget<TextButton>(find.byKey(SessionGateKeys.logout)).onPressed,
      isNotNull,
    );
  });
}
