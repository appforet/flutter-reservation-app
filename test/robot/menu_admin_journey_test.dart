// スタッフのメニュー管理（#12）の一連の操作: スタッフが設定からメニューを追加し、
// 別のメニューを非公開にする → お客さんのメニュー選択に、追加したメニューが最後に並び、
// 非公開にしたメニューは出ない（要件 55・56）。
//
// 偽物のリポジトリでアプリ全体を `flutter test` で動かす。操作の対象は、文言の変更で
// 壊れない Key で探す。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';
import 'package:reservation_app/features/menu/presentation/menu_edit_page.dart';
import 'package:reservation_app/features/menu/presentation/staff_menus_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/store_settings/presentation/settings_page.dart';

import '../support/app_harness.dart';

void main() {
  testWidgets('スタッフが追加したメニューは最後に並び、非公開にしたメニューはお客さんのメニュー選択に出ない', (
    tester,
  ) async {
    final app = await AppHarness.pump(tester, size: const Size(390, 1000));

    // スタッフとしてログインし、設定 → メニューと進む。
    await app.tap(LoginPage.tryAsStaffKey);
    await app.tap(AppTabKeys.staffSettings);
    await app.tap(SettingsKeys.menus);
    expect(app.location, AppRoutes.staffMenus);

    // メニューを追加する。
    await app.tap(StaffMenusKeys.add);
    expect(app.location, AppRoutes.staffMenuNew);
    await app.enterText(MenuEditKeys.name, '足つぼ');
    await app.tap(MenuEditKeys.image(MenuImage.legs));
    await app.tap(MenuEditKeys.duration(30));
    await app.enterText(MenuEditKeys.price, '3000');
    await app.tap(MenuEditKeys.save);
    final addedId = app.menus.all.value.last.id;

    // 一覧に戻ると、追加したメニューが最後に並ぶ。
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(app.location, AppRoutes.staffMenus);
    expect(
      tester.getTopLeft(find.byKey(StaffMenusKeys.row(addedId))).dy,
      greaterThan(
        tester.getTopLeft(find.byKey(StaffMenusKeys.row('kata-kubi-30'))).dy,
      ),
    );

    // 「全身整体（90 分）」を非公開にする。
    // 追加のときの「保存しました」が消えてから操作する（出ている間は「保存する」に重なる）。
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await app.tap(StaffMenusKeys.row('zenshin-90'));
    await app.tap(MenuEditKeys.published);
    await app.tap(MenuEditKeys.save);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(
      find.byKey(StaffMenusKeys.unpublished('zenshin-90')),
      findsOneWidget,
    );

    // ログアウトして、お客さんとしてメニュー選択を開く。
    await app.tap(AccountMenuButton.buttonKey);
    await app.tap(AccountMenuButton.logoutItemKey);
    await app.tap(LoginPage.tryAsCustomerKey);
    await app.tap(AppTabKeys.customerReserve);
    expect(app.location, AppRoutes.reserve);

    expect(find.byKey(MenuSelectionKeys.card('zenshin-90')), findsNothing);
    expect(find.byKey(MenuSelectionKeys.card('zenshin-60')), findsOneWidget);
    final added = find.byKey(MenuSelectionKeys.card(addedId));
    await tester.ensureVisible(added);
    expect(added, findsOneWidget);
    expect(
      tester.getTopLeft(added).dy,
      greaterThan(
        tester
            .getTopLeft(find.byKey(MenuSelectionKeys.card('kata-kubi-30')))
            .dy,
      ),
    );
  });
}
