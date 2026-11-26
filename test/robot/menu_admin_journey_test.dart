// スタッフのメニュー管理（#12・#99）の一連の操作: スタッフが設定からメニュー管理に進み、
// メニューを追加し、別のメニューを削除する → お客さんのメニュー選択に、追加したメニューが
// 最後に並び、削除したメニューと非公開のメニューは出ない（要件 55・56）。
//
// 偽物のリポジトリでアプリ全体を `flutter test` で動かす。操作の対象は、文言の変更で
// 壊れない Key で探す。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/presentation/menu_edit_page.dart';
import 'package:reservation_app/features/menu/presentation/staff_menus_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/store_settings/presentation/settings_page.dart';

import '../support/app_harness.dart';
import '../support/fake_menu_repository.dart';

/// 非公開のメニュー（公開の切り替えは後続の Spec で足すので、初めから非公開で置く）。
const _hidden = Menu(
  id: 'head-30',
  name: '季節限定 ヘッドケア',
  durationMinutes: 30,
  priceYen: 3000,
  isPublished: false,
);

void main() {
  testWidgets('スタッフが追加したメニューは最後に並び、削除したメニューと非公開のメニューはお客さんのメニュー選択に出ない', (
    tester,
  ) async {
    final app = await AppHarness.pump(
      tester,
      size: const Size(390, 1000),
      menus: FakeMenuRepository(menus: [...seedMenus, _hidden]),
    );

    // スタッフとしてログインし、設定 → メニュー管理と進む。
    await app.openLogin();
    await app.tap(LoginPage.tryAsStaffKey);
    await app.tap(AppTabKeys.staffSettings);
    await app.tap(SettingsKeys.menus);
    expect(app.location, AppRoutes.staffMenus);

    // メニューを追加する。
    await app.tap(StaffMenusKeys.add);
    expect(app.location, AppRoutes.staffMenuNew);
    await app.enterText(MenuEditKeys.name, '足つぼ');
    await app.tap(MenuEditKeys.duration(30));
    await app.enterText(MenuEditKeys.price, '3000');
    await app.tap(MenuEditKeys.save);
    final addedId = app.menus.all.value.last.id;

    // 一覧に戻ると、追加したメニューが最後に並ぶ。非公開のメニューには印が付く。
    await app.tap(AppTopBarKeys.back);
    expect(app.location, AppRoutes.staffMenus);
    expect(find.byKey(StaffMenusKeys.unpublished(_hidden.id)), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(StaffMenusKeys.row(addedId))).dy,
      greaterThan(
        tester.getTopLeft(find.byKey(StaffMenusKeys.row('kata-kubi-30'))).dy,
      ),
    );

    // 「全身整体（90 分）」を削除する。メニュー管理に戻り、一覧から消える。
    await app.tap(StaffMenusKeys.row('zenshin-90'));
    await app.tap(MenuEditKeys.delete);
    await app.tap(DeleteMenuDialog.confirmKey);
    expect(app.location, AppRoutes.staffMenus);
    expect(find.byKey(StaffMenusKeys.row('zenshin-90')), findsNothing);

    // 設定に戻ってログアウトし、お客さんとしてメニュー選択を開く。
    await app.tap(AppTabKeys.staffSettings);
    await app.tap(AccountMenuButton.buttonKey);
    await app.tap(AccountMenuButton.logoutItemKey);
    // ログアウトの確認は、スタッフにも出る（#87 要件 32、L17）。
    await app.tap(LogoutDialog.confirmKey);
    await app.openLogin();
    await app.tap(LoginPage.tryAsCustomerKey);
    await app.tap(AppTabKeys.customerReserve);
    expect(app.location, AppRoutes.reserve);

    expect(find.byKey(MenuSelectionKeys.card('zenshin-90')), findsNothing);
    expect(find.byKey(MenuSelectionKeys.card(_hidden.id)), findsNothing);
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
