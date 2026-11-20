import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_view.dart';
import 'package:reservation_app/features/menu/presentation/staff_menus_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_menu_repository.dart';

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

const _hidden = Menu(
  id: 'hidden-120',
  name: '腰の集中ケア',
  durationMinutes: 120,
  priceYen: 12000,
  isPublished: false,
);

/// スタッフでログインして、メニュー一覧を開く。
Future<AppHarness> _openMenus(
  WidgetTester tester, {
  FakeMenuRepository? menus,
  bool settle = true,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _staff),
    menus: menus,
  );
  app.router.go(AppRoutes.staffMenus);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
  return app;
}

Finder _textIn(Key key, String text) =>
    find.descendant(of: find.byKey(key), matching: find.text(text));

/// [menuId] の行に出ている画像の種類。
MenuImage _imageOf(WidgetTester tester, String menuId) => tester
    .widget<MenuImageView>(
      find.descendant(
        of: find.byKey(StaffMenusKeys.row(menuId)),
        matching: find.byType(MenuImageView),
      ),
    )
    .image;

/// 行の Key の、上から順の並び。
List<String> _rowOrder(WidgetTester tester, List<String> ids) {
  final sorted = [...ids]
    ..sort(
      (a, b) => tester
          .getTopLeft(find.byKey(StaffMenusKeys.row(a)))
          .dy
          .compareTo(tester.getTopLeft(find.byKey(StaffMenusKeys.row(b))).dy),
    );
  return sorted;
}

void main() {
  testWidgets('見出し「メニュー」と、追加した順のメニュー（名前・所要時間・料金）と「メニューを追加」が出る', (
    tester,
  ) async {
    await _openMenus(tester);

    expect(find.widgetWithText(AppBar, 'メニュー'), findsOneWidget);
    final ids = [for (final menu in seedMenus) menu.id];
    expect(_rowOrder(tester, ids), ids);
    expect(
      _textIn(StaffMenusKeys.row('zenshin-60'), '全身整体'),
      findsOneWidget,
    );
    expect(
      _textIn(StaffMenusKeys.row('zenshin-60'), '60分　6,000円'),
      findsOneWidget,
    );
    expect(
      _textIn(StaffMenusKeys.row('kata-kubi-30'), '30分　3,500円'),
      findsOneWidget,
    );
    expect(_textIn(StaffMenusKeys.add, 'メニューを追加'), findsOneWidget);
  });

  testWidgets('非公開のメニューも、「非公開」と付けて追加した順に並ぶ', (tester) async {
    await _openMenus(
      tester,
      menus: FakeMenuRepository(menus: [...seedMenus, _hidden]),
    );

    expect(find.byKey(StaffMenusKeys.row(_hidden.id)), findsOneWidget);
    expect(
      _textIn(StaffMenusKeys.unpublished(_hidden.id), '非公開'),
      findsOneWidget,
    );
    expect(find.byKey(StaffMenusKeys.unpublished('zenshin-60')), findsNothing);
    expect(
      _rowOrder(tester, ['zenshin-60', _hidden.id, 'kata-kubi-30']),
      ['zenshin-60', 'kata-kubi-30', _hidden.id],
    );
  });

  testWidgets('各行にメニューの画像が出る。imageKey なし・知らない値は既定の画像', (tester) async {
    await _openMenus(
      tester,
      menus: FakeMenuRepository(
        menus: [
          ...seedMenus,
          _hidden,
          _hidden.copyWith(id: 'unknown', imageKey: 'neck'),
        ],
      ),
    );

    expect(_imageOf(tester, 'zenshin-60'), MenuImage.fullBody);
    expect(_imageOf(tester, 'kata-kubi-30'), MenuImage.shoulderNeck);
    expect(_imageOf(tester, _hidden.id), MenuImage.fallback);
    expect(_imageOf(tester, 'unknown'), MenuImage.fallback);
  });

  testWidgets('読み込み中は進行表示を出す', (tester) async {
    final menus = FakeMenuRepository()..all.hold = true;
    await _openMenus(tester, menus: menus, settle: false);

    expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
    expect(find.byKey(StaffMenusKeys.list), findsNothing);
  });

  testWidgets('読み込みに失敗したら「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
    tester,
  ) async {
    final menus = FakeMenuRepository()..all.error = StateError('読めない');
    final app = await _openMenus(tester, menus: menus);

    expect(_textIn(AsyncSectionKeys.failed, '読み込めませんでした'), findsOneWidget);
    expect(find.byKey(StaffMenusKeys.list), findsNothing);
    // 失敗しても、メニューの追加には進める。
    expect(find.byKey(StaffMenusKeys.add), findsOneWidget);

    menus.all.error = null;
    await app.tap(AsyncSectionKeys.retry);
    expect(find.byKey(StaffMenusKeys.row('zenshin-60')), findsOneWidget);
  });

  testWidgets('メニューが 1 つもないときは、行を出さず「メニューを追加」だけを出す', (tester) async {
    await _openMenus(tester, menus: FakeMenuRepository(menus: const []));

    expect(find.byKey(StaffMenusKeys.list), findsOneWidget);
    expect(find.byKey(AsyncSectionKeys.failed), findsNothing);
    expect(find.byType(MenuImageView), findsNothing);
    expect(find.byKey(StaffMenusKeys.add), findsOneWidget);
  });

  testWidgets('開いている間にメニューが変わったら、一覧も変わる', (tester) async {
    final menus = FakeMenuRepository();
    await _openMenus(tester, menus: menus);

    menus.all.emit([...seedMenus, _hidden]);
    await tester.pumpAndSettle();

    expect(find.byKey(StaffMenusKeys.row(_hidden.id)), findsOneWidget);
  });

  testWidgets('行を押すとメニューの編集に、「メニューを追加」でメニューの追加に進む', (tester) async {
    final app = await _openMenus(tester);

    await app.tap(StaffMenusKeys.row('kata-kubi-30'));
    expect(app.location, AppRoutes.staffMenuEdit('kata-kubi-30'));

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(app.location, AppRoutes.staffMenus);

    await app.tap(StaffMenusKeys.add);
    expect(app.location, AppRoutes.staffMenuNew);
  });

  testWidgets('メニューの編集から戻って通知が出ている間も、いちばん下の行を通知と「メニューを追加」の上に出して押せる（#56）', (
    tester,
  ) async {
    final app = await _openMenus(
      tester,
      menus: FakeMenuRepository(
        menus: [
          for (var i = 1; i <= 12; i++)
            Menu(
              id: 'menu-$i',
              name: 'メニュー $i',
              durationMinutes: 30,
              priceYen: 1000,
              isPublished: true,
            ),
        ],
      ),
    );
    showAppSnackBar(
      tester.element(find.byType(StaffMenusPage)),
      '保存しました',
      error: false,
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byKey(StaffMenusKeys.list), const Offset(0, -3000));
    await tester.pumpAndSettle();
    final last = find.byKey(StaffMenusKeys.row('menu-12'));
    expect(
      tester.getRect(last).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(SnackBar)).top),
    );
    expect(
      tester.getRect(last).bottom,
      lessThanOrEqualTo(tester.getRect(find.byKey(StaffMenusKeys.add)).top),
    );
    await tester.tap(last);
    await tester.pumpAndSettle();

    expect(app.location, AppRoutes.staffMenuEdit('menu-12'));
  });
}
