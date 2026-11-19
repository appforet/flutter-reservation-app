import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';

const _confirm = 'ログアウトすると、このデモで入れた予約は見られなくなります';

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

  testWidgets('メールアドレスのお客さんは、確認なしでログアウトしてログイン画面に移る', (tester) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(
        signedInUser: const AuthUser(uid: 'c1', isAnonymous: false),
      ),
    );

    await _openLogout(app);

    expect(find.text(_confirm), findsNothing);
    expect(app.auth.calls.last, 'signOut');
    expect(app.location, '/login');
  });

  testWidgets('スタッフも、右上のメニューからログアウトできる', (tester) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(
        signedInUser: const AuthUser(uid: 'demo-staff', isAnonymous: false),
      ),
    );
    await app.open('/staff/settings/hours');

    await _openLogout(app);

    expect(app.location, '/login');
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
      expect(find.text(_confirm), findsOneWidget);
      expect(app.auth.calls, isNot(contains('signOut')));

      await app.tap(AnonymousLogoutDialog.confirmKey);

      expect(app.auth.calls.last, 'signOut');
      expect(app.location, '/login');
    });

    testWidgets('確認で「戻る」を選ぶと、ログアウトしない', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(
          signedInUser: const AuthUser(uid: 'a1', isAnonymous: true),
        ),
      );

      await _openLogout(app);
      await app.tap(AnonymousLogoutDialog.cancelKey);

      expect(find.text(_confirm), findsNothing);
      expect(app.auth.calls, isNot(contains('signOut')));
      expect(app.location, '/home');
    });
  });
}
