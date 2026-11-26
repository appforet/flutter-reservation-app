import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';

Future<void> _openLogout(AppHarness app) async {
  await app.tap(AccountMenuButton.buttonKey);
  await app.tap(AccountMenuButton.logoutItemKey);
}

void main() {
  testWidgets('右上のメニューの項目は「ログアウト」だけである', (tester) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(
        signedInUser: const AuthUser(uid: 'c1', isAnonymous: false),
      ),
    );

    await app.tap(AccountMenuButton.buttonKey);

    expect(find.byType(PopupMenuItem<void>), findsOneWidget);
    expect(find.text('ログアウト'), findsOneWidget);
  });

  group('メールアドレスのお客さん', () {
    Future<AppHarness> pump(WidgetTester tester) => AppHarness.pump(
      tester,
      auth: FakeAuthRepository(
        signedInUser: const AuthUser(uid: 'c1', isAnonymous: false),
      ),
    );

    testWidgets('メールアドレスの本文で確認を出し、「ログアウト」でログアウトしてようこそに移る', (
      tester,
    ) async {
      final app = await pump(tester);

      await _openLogout(app);
      expect(find.byType(LogoutDialog), findsOneWidget);
      expect(find.text('次回はメールアドレスとパスワードでログインします。'), findsOneWidget);
      expect(app.auth.calls, isNot(contains('signOut')));

      await app.tap(LogoutDialog.confirmKey);

      expect(find.byType(LogoutDialog), findsNothing);
      expect(app.auth.calls.last, 'signOut');
      expect(app.location, '/welcome');
    });

    testWidgets('確認で「戻る」を選ぶと、ログアウトしない', (tester) async {
      final app = await pump(tester);

      await _openLogout(app);
      await app.tap(LogoutDialog.cancelKey);

      expect(find.byType(LogoutDialog), findsNothing);
      expect(app.auth.calls, isNot(contains('signOut')));
      expect(app.location, '/home');
    });
  });

  testWidgets('スタッフも、右上のメニューからログアウトできる', (tester) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(
        signedInUser: const AuthUser(uid: 'demo-staff', isAnonymous: false),
      ),
    );
    await app.open('/staff/settings');

    await _openLogout(app);
    expect(find.text('次回はメールアドレスとパスワードでログインします。'), findsOneWidget);
    await app.tap(LogoutDialog.confirmKey);

    expect(app.location, '/welcome');
  });

  group('匿名アカウントのお客さん', () {
    testWidgets('確認を出し、「ログアウト」でログアウトする', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(
          signedInUser: const AuthUser(uid: 'a1', isAnonymous: true),
        ),
      );

      await _openLogout(app);
      expect(find.byType(LogoutDialog), findsOneWidget);
      expect(find.text('ログアウトすると、このデモで入れた予約は見られなくなります'), findsOneWidget);
      expect(app.auth.calls, isNot(contains('signOut')));

      await app.tap(LogoutDialog.confirmKey);

      expect(app.auth.calls.last, 'signOut');
      expect(app.location, '/welcome');
    });

    testWidgets('確認で「戻る」を選ぶと、ログアウトしない', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(
          signedInUser: const AuthUser(uid: 'a1', isAnonymous: true),
        ),
      );

      await _openLogout(app);
      await app.tap(LogoutDialog.cancelKey);

      expect(find.byType(LogoutDialog), findsNothing);
      expect(app.auth.calls, isNot(contains('signOut')));
      expect(app.location, '/home');
    });
  });
}
