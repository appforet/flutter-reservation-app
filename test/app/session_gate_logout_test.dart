import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';

import '../support/app_harness.dart';
import '../support/fake_auth_repository.dart';

const _confirm = 'ログアウトすると、このデモで入れた予約は見られなくなります';

/// [user] でログインし、役割の読み込みに失敗した画面を出す。
Future<AppHarness> _pumpFailed(WidgetTester tester, AuthUser user) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: user),
  );
  app.members.emitError(user.uid, const AuthNetworkException());
  await tester.pumpAndSettle();
  expect(find.text('読み込めませんでした'), findsOneWidget);
  return app;
}

void main() {
  testWidgets('役割の読み込みに失敗した画面に、再試行と並んで「ログアウト」を出す', (tester) async {
    await _pumpFailed(tester, const AuthUser(uid: 'c1', isAnonymous: false));

    expect(find.byKey(SessionGateKeys.retry), findsOneWidget);
    expect(find.byKey(SessionGateKeys.logout), findsOneWidget);
    expect(find.text('ログアウト'), findsOneWidget);
  });

  testWidgets('新規登録したお客さんは、確認なしでログアウトしてログイン画面に移る', (tester) async {
    final app = await _pumpFailed(
      tester,
      const AuthUser(uid: 'c1', isAnonymous: false, email: 'c@example.com'),
    );

    await app.tap(SessionGateKeys.logout);

    expect(find.text(_confirm), findsNothing);
    expect(app.auth.calls.last, 'signOut');
    expect(app.location, '/login');
    expect(find.byType(LoginPage), findsOneWidget);
  });

  testWidgets('スタッフは、確認なしでログアウトしてログイン画面に移る', (tester) async {
    final app = await _pumpFailed(
      tester,
      const AuthUser(uid: 'demo-staff', isAnonymous: false),
    );

    await app.tap(SessionGateKeys.logout);

    expect(find.text(_confirm), findsNothing);
    expect(app.auth.calls.last, 'signOut');
    expect(app.location, '/login');
  });

  group('匿名アカウントのお客さん', () {
    const anonymous = AuthUser(uid: 'a1', isAnonymous: true);

    testWidgets('確認を出し、「ログアウト」でログアウトしてログイン画面に移る', (tester) async {
      final app = await _pumpFailed(tester, anonymous);

      await app.tap(SessionGateKeys.logout);
      expect(find.text(_confirm), findsOneWidget);
      expect(app.auth.calls, isNot(contains('signOut')));

      await app.tap(AnonymousLogoutDialog.confirmKey);

      expect(app.auth.calls.last, 'signOut');
      expect(app.location, '/login');
      expect(find.byType(LoginPage), findsOneWidget);
    });

    testWidgets('確認で「戻る」を選ぶと、ログアウトせず、失敗の画面のままになる', (tester) async {
      final app = await _pumpFailed(tester, anonymous);

      await app.tap(SessionGateKeys.logout);
      await app.tap(AnonymousLogoutDialog.cancelKey);

      expect(find.text(_confirm), findsNothing);
      expect(app.auth.calls, isNot(contains('signOut')));
      expect(find.text('読み込めませんでした'), findsOneWidget);
      expect(find.byKey(SessionGateKeys.retry), findsOneWidget);
    });
  });

  testWidgets('ログアウトに失敗したときは、エラーを記録して失敗の画面のままになる', (tester) async {
    final app = await _pumpFailed(
      tester,
      const AuthUser(uid: 'c1', isAnonymous: false),
    );
    app.auth.signOutError = const AuthNetworkException();

    await app.tap(SessionGateKeys.logout);

    expect(app.auth.calls.last, 'signOut');
    expect(app.logger.errors.last, 'ログアウトできませんでした');
    expect(find.text('読み込めませんでした'), findsOneWidget);
  });
}
