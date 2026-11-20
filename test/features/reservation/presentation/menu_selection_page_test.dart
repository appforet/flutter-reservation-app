import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/widgets/app_glass_tab_bar.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_view.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_menu_repository.dart';

const _customer = AuthUser(uid: 'c1', isAnonymous: true, displayName: 'ゲスト');

Future<AppHarness> _openMenuSelection(
  WidgetTester tester, {
  FakeMenuRepository? menus,
  bool settle = true,
}) async {
  // 最初に開くホームもメニューを読むので、読み込み中のままのときは
  // pumpAndSettle を使えない（進行表示が回り続ける）。
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _customer),
    menus: menus,
    settle: settle,
  );
  app.router.go('/reserve');
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // 経路の切り替えと画面の組み立てを待つ。
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
  return app;
}

MenuImage _imageIn(WidgetTester tester, String menuId) => tester
    .widget<MenuImageView>(
      find.descendant(
        of: find.byKey(MenuSelectionKeys.card(menuId)),
        matching: find.byType(MenuImageView),
      ),
    )
    .image;

void main() {
  testWidgets('見出しと手順の表示があり、公開中のメニューが追加した順にカードで並ぶ', (tester) async {
    await _openMenuSelection(tester);

    expect(find.text('メニューを選んでください'), findsOneWidget);
    expect(find.text('メニュー'), findsOneWidget);
    expect(find.text('日時'), findsOneWidget);
    expect(find.text('確認'), findsOneWidget);

    final ys = [
      for (final menu in seedMenus)
        tester.getTopLeft(find.byKey(MenuSelectionKeys.card(menu.id))).dy,
    ];
    expect(ys, orderedEquals([...ys]..sort()));

    final first = find.byKey(MenuSelectionKeys.card('zenshin-60'));
    for (final text in ['全身整体', '60分', '6,000円（税込）']) {
      expect(
        find.descendant(of: first, matching: find.text(text)),
        findsOneWidget,
      );
    }
    expect(_imageIn(tester, 'zenshin-60'), MenuImage.fullBody);
    expect(_imageIn(tester, 'kata-kubi-30'), MenuImage.shoulderNeck);
  });

  testWidgets('imageKey がない・知らない値のメニューは、既定の画像になる', (tester) async {
    await _openMenuSelection(
      tester,
      menus: FakeMenuRepository(
        menus: const [
          Menu(
            id: 'none',
            name: '画像なし',
            durationMinutes: 30,
            priceYen: 1000,
            isPublished: true,
          ),
          Menu(
            id: 'unknown',
            name: '知らない画像',
            durationMinutes: 30,
            priceYen: 1000,
            isPublished: true,
            imageKey: 'neck_v2',
          ),
        ],
      ),
    );

    expect(_imageIn(tester, 'none'), MenuImage.fallback);
    expect(_imageIn(tester, 'unknown'), MenuImage.fallback);
  });

  testWidgets('公開中のメニューが 1 つもないときは「現在予約できるメニューはありません」', (tester) async {
    await _openMenuSelection(
      tester,
      menus: FakeMenuRepository(menus: const []),
    );

    expect(find.text('現在予約できるメニューはありません'), findsOneWidget);
  });

  testWidgets('読み込み中は一覧の部分に進行表示を出す', (tester) async {
    final menus = FakeMenuRepository()..all.hold = true;
    await _openMenuSelection(tester, menus: menus, settle: false);

    expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
    expect(find.text('予約する'), findsWidgets, reason: '上部バーと下部タブは出したまま');

    menus.all.release();
    await tester.pumpAndSettle();
    expect(find.byKey(AsyncSectionKeys.loading), findsNothing);
    expect(find.byKey(MenuSelectionKeys.card('zenshin-60')), findsOneWidget);
  });

  testWidgets('失敗したら一覧の部分に「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
    tester,
  ) async {
    final menus = FakeMenuRepository()..all.error = Exception('offline');
    final app = await _openMenuSelection(tester, menus: menus);

    expect(find.text('読み込めませんでした'), findsOneWidget);
    expect(find.text('再試行'), findsOneWidget);
    expect(find.byKey(const ValueKey('page:/reserve')), findsOneWidget);

    menus.all.error = null;
    await app.tap(AsyncSectionKeys.retry);

    expect(menus.all.listenCount, 2);
    expect(find.text('読み込めませんでした'), findsNothing);
    expect(find.byKey(MenuSelectionKeys.card('zenshin-60')), findsOneWidget);
  });

  testWidgets('メニューのカードを押すと、そのメニューの日時選択に進む', (tester) async {
    final app = await _openMenuSelection(tester);

    await app.tap(MenuSelectionKeys.card('kata-kubi-30'));

    expect(app.location, '/reserve/datetime');
    expect(find.text('肩・首集中ケア'), findsOneWidget);
  });

  testWidgets('日時選択から「予約する」タブでメニュー選択に戻ったあとも、カードで先へ進める', (
    tester,
  ) async {
    final app = await _openMenuSelection(tester);
    await app.tap(MenuSelectionKeys.card('kata-kubi-30'));
    expect(app.location, '/reserve/datetime');

    // 「予約する」タブでは、メニュー選択の画面は作り直されずに残る。
    await app.tap(AppTabKeys.customerReserve);
    expect(app.location, '/reserve');

    await app.tap(MenuSelectionKeys.card('kata-kubi-30'));
    expect(app.location, '/reserve/datetime');
  });

  testWidgets('メニューが多くても、最後のカードが浮いたタブバーに隠れない位置までスクロールできる', (
    tester,
  ) async {
    final many = [
      for (var i = 0; i < 8; i++)
        Menu(
          id: 'menu-$i',
          name: 'メニュー $i',
          durationMinutes: 60,
          priceYen: 6000,
          isPublished: true,
          imageKey: 'full_body',
        ),
    ];
    await _openMenuSelection(tester, menus: FakeMenuRepository(menus: many));

    await tester.drag(
      find.byKey(MenuSelectionKeys.card('menu-0')),
      const Offset(0, -5000),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getRect(find.byKey(MenuSelectionKeys.card('menu-7'))).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(AppGlassTabBar)).top),
    );
  });

  testWidgets('通知が出ている間も、いちばん下のメニューのカードを通知の上に出して押せる（#56）', (
    tester,
  ) async {
    // 予約の確定に失敗すると、通知を出してメニュー選択に戻る（要件 42・55）。
    final app = await _openMenuSelection(
      tester,
      menus: FakeMenuRepository(
        menus: [
          for (var i = 1; i <= 8; i++)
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
      tester.element(find.byType(MenuSelectionPage)),
      'メニューの内容が変わりました',
      error: true,
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    final last = find.byKey(MenuSelectionKeys.card('menu-8'));
    final snackBar = tester.getRect(find.byType(SnackBar));
    final tabBar = tester.getRect(find.byType(AppGlassTabBar));
    expect(
      snackBar.bottom,
      lessThanOrEqualTo(tabBar.top),
      reason: '通知は浮いたタブバーの上に出る（#36）',
    );
    expect(
      tester.getRect(last).bottom,
      lessThanOrEqualTo(snackBar.top),
      reason: '最後のカードは、通知にもタブバーにも隠れない',
    );
    await tester.tap(last);
    await tester.pumpAndSettle();

    expect(app.location, '/reserve/datetime');
  });
}
