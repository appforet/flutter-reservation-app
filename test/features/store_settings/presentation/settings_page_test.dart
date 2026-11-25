import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/store_settings/presentation/settings_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

Future<AppHarness> _openSettings(WidgetTester tester) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _staff),
  );
  await app.tap(AppTabKeys.staffSettings);
  return app;
}

Finder _textIn(Key key, String text) =>
    find.descendant(of: find.byKey(key), matching: find.text(text));

void main() {
  testWidgets('「設定」タブで、見出し「設定」と「営業時間」「休業日」「メニュー」の 3 行が並ぶ', (
    tester,
  ) async {
    final app = await _openSettings(tester);

    expect(app.location, AppRoutes.staffSettings);
    expect(find.widgetWithText(AppBar, '設定'), findsOneWidget);
    expect(_textIn(SettingsKeys.hours, '営業時間'), findsOneWidget);
    expect(_textIn(SettingsKeys.closedDays, '休業日'), findsOneWidget);
    expect(_textIn(SettingsKeys.menus, 'メニュー'), findsOneWidget);
    // 上から「営業時間」「休業日」「メニュー」の順。
    final tops = [
      for (final key in [
        SettingsKeys.hours,
        SettingsKeys.closedDays,
        SettingsKeys.menus,
      ])
        tester.getTopLeft(find.byKey(key)).dy,
    ];
    expect(tops, orderedEquals([...tops]..sort()));
  });

  for (final (key, location) in [
    (SettingsKeys.hours, AppRoutes.staffHours),
    (SettingsKeys.closedDays, AppRoutes.staffClosedDays),
  ]) {
    testWidgets('行を押すと $location に進み、戻ると設定に戻る', (tester) async {
      final app = await _openSettings(tester);

      await app.tap(key);
      expect(app.location, location);
      expect(find.byKey(AppPageKeys.of(location)), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(app.location, AppRoutes.staffSettings);
    });
  }

  testWidgets('「メニュー」を押すとメニュー管理（/staff/menus）に進み、下部タブの「設定」で設定に戻る', (
    tester,
  ) async {
    final app = await _openSettings(tester);

    await app.tap(SettingsKeys.menus);
    expect(app.location, AppRoutes.staffMenus);
    expect(find.byKey(AppPageKeys.of(AppRoutes.staffMenus)), findsOneWidget);
    // メニュー管理は「メニュー」のタブ（#101）の最初の画面になるので、戻るは置かない。
    expect(find.byType(BackButton), findsNothing);

    await app.tap(AppTabKeys.staffSettings);
    expect(app.location, AppRoutes.staffSettings);
  });
}
