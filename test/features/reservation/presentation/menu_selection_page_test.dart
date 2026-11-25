import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/widgets/app_glass_tab_bar.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_view.dart';
import 'package:reservation_app/features/reservation/presentation/booking_action_bar.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_menu_repository.dart';

const _customer = AuthUser(uid: 'c1', isAnonymous: true, displayName: 'ゲスト');

Future<AppHarness> _openMenuSelection(
  WidgetTester tester, {
  FakeMenuRepository? menus,
  bool settle = true,
  String path = '/reserve',
}) async {
  // 最初に開くホームもメニューを読むので、読み込み中のままのときは
  // pumpAndSettle を使えない（進行表示が回り続ける）。
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _customer),
    menus: menus,
    settle: settle,
  );
  app.router.go(path);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // 経路の切り替えと画面の組み立てを待つ。
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
  return app;
}

String _selectedText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(MenuSelectionKeys.selected)).data!;

bool _nextEnabled(WidgetTester tester) =>
    tester
        .widget<ButtonStyleButton>(
          find.descendant(
            of: find.byKey(MenuSelectionKeys.next),
            matching: find.byType(FilledButton),
          ),
        )
        .onPressed !=
    null;

/// [menuId] のカードを押して選び、「日時を選ぶ」で日時選択に進む。
Future<void> _choose(AppHarness app, String menuId) async {
  await app.tap(MenuSelectionKeys.card(menuId));
  await app.tap(MenuSelectionKeys.next);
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
    for (final text in ['全身整体', '60分・¥6,000']) {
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
    expect(
      find.byType(BookingActionBar),
      findsNothing,
      reason: '選べるメニューがないので「日時を選ぶ」も出さない',
    );
  });

  testWidgets('読み込み中は一覧の部分に進行表示を出す', (tester) async {
    final menus = FakeMenuRepository()..all.hold = true;
    await _openMenuSelection(tester, menus: menus, settle: false);

    expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
    expect(find.text('ご予約'), findsOneWidget, reason: '上部バーは出したまま');
    expect(find.text('予約する'), findsOneWidget, reason: '下部タブは出したまま');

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

  testWidgets('最初は何も選んでおらず、「日時を選ぶ」は押せない', (tester) async {
    await _openMenuSelection(tester);

    expect(_selectedText(tester), '未選択');
    expect(_nextEnabled(tester), isFalse);
  });

  testWidgets('メニューのカードを押すと、そのメニューを選び、「選択中」に名前と所要時間が出る', (
    tester,
  ) async {
    final app = await _openMenuSelection(tester);

    await app.tap(MenuSelectionKeys.card('kata-kubi-30'));

    expect(app.location, '/reserve', reason: '押しただけでは進まない');
    expect(_selectedText(tester), '肩・首集中ケア（30分）');
    expect(_nextEnabled(tester), isTrue);
    bool selected(String id) => tester
        .widget<Semantics>(
          find
              .descendant(
                of: find.byKey(MenuSelectionKeys.card(id)),
                matching: find.byType(Semantics),
              )
              .first,
        )
        .properties
        .selected!;
    expect(selected('kata-kubi-30'), isTrue);
    expect(selected('zenshin-60'), isFalse);

    // 別のカードを押すと、選び直せる。
    await app.tap(MenuSelectionKeys.card('zenshin-60'));
    expect(_selectedText(tester), '全身整体（60分）');
    expect(selected('kata-kubi-30'), isFalse);
  });

  testWidgets('「日時を選ぶ」で、選んだメニューの日時選択に進む', (tester) async {
    final app = await _openMenuSelection(tester);

    await _choose(app, 'kata-kubi-30');

    expect(app.location, '/reserve/datetime');
    expect(find.text('肩・首集中ケア（30分）'), findsOneWidget);
  });

  testWidgets('「日時を選ぶ」をすばやく 2 回押しても、日時選択は 1 枚だけ開く', (tester) async {
    final app = await _openMenuSelection(tester);
    await app.tap(MenuSelectionKeys.card('zenshin-60'));

    await tester.tap(find.byKey(MenuSelectionKeys.next));
    await tester.tap(find.byKey(MenuSelectionKeys.next), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.byType(DatetimeSelectionPage), findsOneWidget);
    await app.tap(AppTopBarKeys.back);
    expect(app.location, '/reserve');
  });

  testWidgets('選んだメニューが非公開になったら、選んでいないことにする', (tester) async {
    final app = await _openMenuSelection(tester);
    await app.tap(MenuSelectionKeys.card('kata-kubi-30'));

    app.menus.all.emit([
      for (final menu in seedMenus)
        if (menu.id != 'kata-kubi-30') menu,
    ]);
    await tester.pumpAndSettle();

    expect(_selectedText(tester), '未選択');
    expect(_nextEnabled(tester), isFalse);
  });

  testWidgets('選んだあとに料金が変わったら、今のメニューで日時選択に進む', (tester) async {
    final app = await _openMenuSelection(tester);
    await app.tap(MenuSelectionKeys.card('zenshin-60'));

    app.menus.all.emit([
      for (final menu in seedMenus)
        if (menu.id == 'zenshin-60') menu.copyWith(priceYen: 7000) else menu,
    ]);
    await tester.pumpAndSettle();
    await app.tap(MenuSelectionKeys.next);

    expect(app.container.read(reservationFlowProvider).menu?.priceYen, 7000);
  });

  testWidgets('上部バーの「戻る」でホームに戻る', (tester) async {
    final app = await _openMenuSelection(tester);

    await app.tap(AppTopBarKeys.back);

    expect(app.location, '/home');
  });

  testWidgets('日時選択から「予約する」タブでメニュー選択に戻ったあとも、カードで先へ進める', (
    tester,
  ) async {
    final app = await _openMenuSelection(tester);
    await _choose(app, 'kata-kubi-30');
    expect(app.location, '/reserve/datetime');

    // 「予約する」タブでは、メニュー選択の画面は作り直されずに残る。
    await app.tap(AppTabKeys.customerReserve);
    expect(app.location, '/reserve');
    expect(_selectedText(tester), '未選択', reason: 'やり直しになる');

    await _choose(app, 'kata-kubi-30');
    expect(app.location, '/reserve/datetime');
  });

  testWidgets('メニューが多くても、最後のカードが下の欄と浮いたタブバーに隠れない位置までスクロールできる', (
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

    final bar = tester.getRect(find.byType(BookingActionBar));
    expect(
      tester.getRect(find.byKey(MenuSelectionKeys.card('menu-7'))).bottom,
      lessThanOrEqualTo(bar.top),
    );
    expect(
      tester.getRect(find.byKey(MenuSelectionKeys.next)).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(AppGlassTabBar)).top),
      reason: '下の欄のボタンは浮いたタブバーの上に置く',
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

    expect(app.container.read(reservationFlowProvider).menu?.id, 'menu-8');
    expect(app.location, '/reserve');
  });

  group('?menuId= で開いたとき（要件 66、ホームのメニューのカードから）', () {
    const unpublished = Menu(
      id: 'hidden-60',
      name: '非公開の整体',
      durationMinutes: 60,
      priceYen: 6000,
      isPublished: false,
    );

    testWidgets('公開中のメニューの ID なら、そのメニューを選んで日時選択に置き換えて進む', (tester) async {
      final app = await _openMenuSelection(
        tester,
        path: '/reserve?menuId=kata-kubi-30',
      );

      expect(app.router.state.uri.toString(), '/reserve/datetime');
      expect(find.byType(DatetimeSelectionPage), findsOneWidget);
      expect(
        find.text('肩・首集中ケア（30分）'),
        findsOneWidget,
        reason: '選んだメニューの欄',
      );
      expect(
        app.container.read(reservationFlowProvider).menu?.id,
        'kata-kubi-30',
      );
    });

    testWidgets('前に選んでいたメニューと日時は残さず、このメニューで始める', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
      );
      // 同じメニューを選び直したときは日時を残す（要件 28）が、ここでは残さない。
      app.container.read(reservationFlowProvider.notifier)
        ..selectMenu(seedMenus.last)
        ..selectStartAt(DateTime.utc(2026, 11, 13, 1));

      await app.open('/reserve?menuId=kata-kubi-30');

      final draft = app.container.read(reservationFlowProvider);
      expect(app.location, '/reserve/datetime');
      expect(draft.menu?.id, 'kata-kubi-30');
      expect(draft.startAt, isNull);
    });

    for (final (label, menuId) in [
      ('存在しない', 'no-such-menu'),
      ('非公開のメニューの', unpublished.id),
    ]) {
      testWidgets('$label ID なら、メニュー選択のまま止まる', (tester) async {
        final app = await _openMenuSelection(
          tester,
          menus: FakeMenuRepository(menus: [...seedMenus, unpublished]),
          path: '/reserve?menuId=$menuId',
        );

        expect(app.location, '/reserve');
        expect(find.byType(MenuSelectionPage), findsOneWidget);
        expect(find.byType(DatetimeSelectionPage), findsNothing);
        expect(
          find.byKey(MenuSelectionKeys.card('zenshin-60')),
          findsOneWidget,
        );
        expect(
          find.byKey(MenuSelectionKeys.card(unpublished.id)),
          findsNothing,
        );
        expect(app.container.read(reservationFlowProvider).menu, isNull);
      });
    }

    testWidgets('読み込み中は、メニュー選択の進行表示のままにし、読み込めたら日時選択に進む', (tester) async {
      final menus = FakeMenuRepository()..all.hold = true;
      final app = await _openMenuSelection(
        tester,
        menus: menus,
        settle: false,
        path: '/reserve?menuId=kata-kubi-30',
      );

      expect(app.location, '/reserve');
      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);

      menus.all.release();
      await tester.pump();
      expect(
        find.byKey(MenuSelectionKeys.card('kata-kubi-30')),
        findsNothing,
        reason: '進む前に一覧を出さない',
      );
      await tester.pumpAndSettle();
      expect(app.location, '/reserve/datetime');
      expect(find.text('肩・首集中ケア（30分）'), findsOneWidget);
    });

    testWidgets('読み込みに失敗したら、メニュー選択の失敗の表示にする', (tester) async {
      final menus = FakeMenuRepository()..all.error = Exception('offline');
      final app = await _openMenuSelection(
        tester,
        menus: menus,
        path: '/reserve?menuId=kata-kubi-30',
      );

      expect(app.location, '/reserve');
      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);

      // 「再試行」で読み込めたら、日時選択に進む。
      menus.all.error = null;
      await app.tap(AsyncSectionKeys.retry);
      expect(app.location, '/reserve/datetime');
      expect(
        app.container.read(reservationFlowProvider).menu?.id,
        'kata-kubi-30',
      );
    });

    testWidgets('読み込み中に「予約する」タブを押したら、読み込めても前の menuId では進まない', (
      tester,
    ) async {
      final menus = FakeMenuRepository()..all.hold = true;
      final app = await _openMenuSelection(
        tester,
        menus: menus,
        settle: false,
        path: '/reserve?menuId=kata-kubi-30',
      );

      await tester.tap(find.byKey(AppTabKeys.customerReserve));
      await tester.pump();
      menus.all.release();
      await tester.pumpAndSettle();

      expect(app.router.state.uri.toString(), '/reserve');
      expect(
        find.byKey(MenuSelectionKeys.card('kata-kubi-30')),
        findsOneWidget,
      );
      expect(app.container.read(reservationFlowProvider).menu, isNull);
    });

    testWidgets('メニュー選択で止まったあとに別の ?menuId= を開くと、そのメニューで進む', (
      tester,
    ) async {
      final app = await _openMenuSelection(
        tester,
        path: '/reserve?menuId=no-such-menu',
      );
      expect(app.location, '/reserve');

      await app.open('/reserve?menuId=kata-kubi-30');

      expect(app.location, '/reserve/datetime');
      expect(
        app.container.read(reservationFlowProvider).menu?.id,
        'kata-kubi-30',
      );
    });

    testWidgets('?menuId= のときは、メニュー選択を切り替えの動きなしで出す（切り替わりを 1 回にする）', (
      tester,
    ) async {
      bool hasPage<T>() => find
          .byWidgetPredicate(
            (widget) => widget is Navigator && widget.pages.any((p) => p is T),
          )
          .evaluate()
          .isNotEmpty;
      final menus = FakeMenuRepository(menus: const []);
      final app = await _openMenuSelection(
        tester,
        menus: menus,
        path: '/reserve?menuId=kata-kubi-30',
      );
      expect(hasPage<NoTransitionPage<void>>(), isTrue);

      app.router.go('/reserve');
      await tester.pumpAndSettle();
      expect(hasPage<NoTransitionPage<void>>(), isFalse);
    });

    testWidgets('日時選択の「戻る」で ?menuId= の付かないメニュー選択に戻り、また進まない', (tester) async {
      final app = await _openMenuSelection(
        tester,
        path: '/reserve?menuId=kata-kubi-30',
      );
      // 日時選択の下にあるので、見えていない。
      final menuSelection = tester.state(
        find.byType(MenuSelectionPage, skipOffstage: false),
      );

      await app.tap(AppTopBarKeys.back);

      expect(app.router.state.uri.toString(), '/reserve');
      expect(find.byType(DatetimeSelectionPage), findsNothing);
      expect(
        tester.state(find.byType(MenuSelectionPage)),
        same(menuSelection),
        reason: 'メニュー選択は作り直さない',
      );
      expect(
        app.container.read(reservationFlowProvider).menu?.id,
        'kata-kubi-30',
        reason: '1 つ前の画面に戻っても、選んだ内容を保持する（要件 28）',
      );
      expect(_selectedText(tester), '肩・首集中ケア（30分）');

      // メニューが更新されても、また進まない。
      app.menus.all.emit([...seedMenus]);
      await tester.pumpAndSettle();
      expect(app.location, '/reserve');
    });
  });

  testWidgets('ほかのタブから /reserve に入ると、前に選んでいたメニューを外す（要件 29）', (tester) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _customer),
    );
    app.container
        .read(reservationFlowProvider.notifier)
        .selectMenu(seedMenus.first);

    await app.open('/reserve');

    expect(app.container.read(reservationFlowProvider).menu, isNull);
  });

  testWidgets('ほかのタブから /reserve/datetime を開き直したとき（Web の戻る・進む）は、選んだ内容を残す', (
    tester,
  ) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _customer),
    );
    app.container
        .read(reservationFlowProvider.notifier)
        .selectMenu(seedMenus.last);

    await app.open('/reserve/datetime');

    expect(app.location, '/reserve/datetime');
    expect(find.text('肩・首集中ケア（30分）'), findsOneWidget);
    expect(
      app.container.read(reservationFlowProvider).menu?.id,
      'kata-kubi-30',
    );
  });
}
