import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';

// 右上のアカウントのメニューは、スタッフの画面だけに残っている（お客さんのログアウトは
// マイページに置き、ホームからは #94 で外した。#87 要件 14）。
Future<AppHarness> _openAsStaff(WidgetTester tester) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(
      signedInUser: const AuthUser(uid: 'demo-staff', isAnonymous: false),
    ),
  );
  await app.open('/staff/settings');
  return app;
}

Future<void> _openLogout(AppHarness app) async {
  await app.tap(AccountMenuButton.buttonKey);
  await app.tap(AccountMenuButton.logoutItemKey);
}

void main() {
  testWidgets('右上のメニューの項目は「ログアウト」だけである', (tester) async {
    final app = await _openAsStaff(tester);

    await app.tap(AccountMenuButton.buttonKey);

    expect(find.byType(PopupMenuItem<void>), findsOneWidget);
    expect(find.text('ログアウト'), findsOneWidget);
  });

  testWidgets('スタッフも、右上のメニューからログアウトできる', (tester) async {
    final app = await _openAsStaff(tester);

    await _openLogout(app);
    expect(find.text('次回はメールアドレスとパスワードでログインします。'), findsOneWidget);
    await app.tap(LogoutDialog.confirmKey);

    expect(app.location, '/welcome');
  });

  testWidgets('確認で「戻る」を選ぶと、ログアウトしない', (tester) async {
    final app = await _openAsStaff(tester);

    await _openLogout(app);
    await app.tap(LogoutDialog.cancelKey);

    expect(find.byType(LogoutDialog), findsNothing);
    expect(app.auth.calls, isNot(contains('signOut')));
    expect(app.location, '/staff/settings');
  });
}
