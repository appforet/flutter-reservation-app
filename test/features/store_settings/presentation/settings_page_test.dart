import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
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
  testWidgets('「設定」タブで、見出し「設定」と「営業時間・予約枠」「メニュー」の 2 行が並ぶ', (
    tester,
  ) async {
    final app = await _openSettings(tester);

    expect(app.location, AppRoutes.staffSettings);
    expect(find.widgetWithText(AppBar, '設定'), findsOneWidget);
    expect(_textIn(SettingsKeys.schedule, '営業時間・予約枠'), findsOneWidget);
    expect(_textIn(SettingsKeys.menus, 'メニュー'), findsOneWidget);
    // 上から「営業時間・予約枠」「メニュー」の順。
    final tops = [
      for (final key in [SettingsKeys.schedule, SettingsKeys.menus])
        tester.getTopLeft(find.byKey(key)).dy,
    ];
    expect(tops, orderedEquals([...tops]..sort()));
  });

  for (final (key, location, back) in [
    (SettingsKeys.schedule, AppRoutes.staffSchedule, AppTopBarKeys.back),
    (SettingsKeys.menus, AppRoutes.staffMenus, null),
  ]) {
    testWidgets('行を押すと $location に進み、戻ると設定に戻る', (tester) async {
      final app = await _openSettings(tester);

      await app.tap(key);
      expect(app.location, location);
      expect(find.byKey(AppPageKeys.of(location)), findsOneWidget);

      await tester.tap(
        back == null ? find.byType(BackButton) : find.byKey(back),
      );
      await tester.pumpAndSettle();
      expect(app.location, AppRoutes.staffSettings);
    });
  }
}
