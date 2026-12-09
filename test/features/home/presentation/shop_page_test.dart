import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/shop_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_tab_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/home/presentation/shop_page.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fake_store_settings_repository.dart';

const _customer = AuthUser(uid: 'c1', isAnonymous: true, displayName: 'ゲスト');

// 既定の今日は 2026-11-12（木）。30 日後は 12 月 12 日（土）。
const _today = JstDate(2026, 11, 12);
const _nov25 = JstDate(2026, 11, 25);
const _dec13 = JstDate(2026, 12, 13);

/// お客さんとしてログインし、お店の画面（`/shop`）を開く。
Future<AppHarness> _openShop(
  WidgetTester tester, {
  FakeStoreSettingsRepository? storeSettings,
  FakeMenuRepository? menus,
  DateTime? now,
  bool settle = true,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _customer),
    storeSettings: storeSettings,
    menus: menus,
    now: now,
    settle: settle,
  );
  app.router.go('/shop');
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // 読み込み中の進行表示が回り続けるので、pumpAndSettle は使えない。
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
  return app;
}

String? _text(WidgetTester tester, Key key) =>
    tester.widget<Text>(find.byKey(key)).data;

Finder _inHours(Finder matching) =>
    find.descendant(of: find.byKey(ShopKeys.hoursSection), matching: matching);

Menu _menu(String id, int minutes, {bool isPublished = true}) => Menu(
  id: id,
  name: id,
  durationMinutes: minutes,
  priceYen: 1000,
  isPublished: isPublished,
);

DayHours _open(int openHour, int closeHour) => DayHours(
  isOpen: true,
  openTime: JstTime(openHour, 0),
  closeTime: JstTime(closeHour, 0),
);

void main() {
  testWidgets('下のタブの「お店」から開け、「お店」を選んだ状態になる', (tester) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _customer),
    );

    await app.tap(AppTabKeys.customerShop);

    expect(app.location, '/shop');
    expect(find.byType(ShopPage), findsOneWidget);
    expect(tester.widget<AppTabBar>(find.byType(AppTabBar)).selectedIndex, 2);
  });

  testWidgets('上部のバーに「お店情報」、本文に店名と「電話する」「予約する」を出す', (tester) async {
    await _openShop(tester);

    expect(find.text('お店情報'), findsOneWidget);
    expect(find.text('ななかまど整体'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(ShopKeys.call),
        matching: find.text('電話する'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(ShopKeys.reserve),
        matching: find.text('予約する'),
      ),
      findsOneWidget,
    );
  });

  group('営業時間・定休日・電話番号', () {
    testWidgets('同じ時刻の曜日をまとめた営業時間と、最終受付の注記、定休日を出す', (tester) async {
      await _openShop(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          hours: BusinessHours(
            byWeekday: {
              DateTime.monday: _open(10, 20),
              DateTime.tuesday: _open(10, 20),
              DateTime.wednesday: _open(10, 20),
              DateTime.thursday: DayHours.defaultClosed,
              DateTime.friday: _open(10, 20),
              DateTime.saturday: _open(10, 20),
              DateTime.sunday: _open(10, 17),
            },
          ),
        ),
      );

      expect(
        _text(tester, ShopKeys.hours),
        '月・火・水・金・土　10:00〜20:00\n'
        '日　10:00〜17:00\n'
        '（最終受付は終了30分前）',
      );
      expect(_text(tester, ShopKeys.closedWeekdays), '木曜日');
    });

    testWidgets('初期データの営業時間（月曜が定休日）', (tester) async {
      await _openShop(tester);

      expect(
        _text(tester, ShopKeys.hours),
        '火・水・木・金・土・日　10:00〜19:00\n（最終受付は終了30分前）',
      );
      expect(_text(tester, ShopKeys.closedWeekdays), '月曜日');
    });

    testWidgets('定休日がないときは「なし」', (tester) async {
      await _openShop(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          hours: BusinessHours(
            byWeekday: {
              for (
                var weekday = DateTime.monday;
                weekday <= DateTime.sunday;
                weekday++
              )
                weekday: _open(10, 19),
            },
          ),
        ),
      );

      expect(_text(tester, ShopKeys.closedWeekdays), 'なし');
    });

    testWidgets('今日から 30 日後までの休業日を「臨時休業」に出し、範囲の外の日は出さない', (tester) async {
      await _openShop(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {_nov25, _dec13},
        ),
      );

      expect(find.text('臨時休業'), findsOneWidget);
      expect(_text(tester, ShopKeys.temporaryClosures), '11月25日（水）');
    });

    testWidgets('休業日がないときは「臨時休業」の行を出さない', (tester) async {
      await _openShop(tester);

      expect(find.text('臨時休業'), findsNothing);
      expect(find.byKey(ShopKeys.temporaryClosures), findsNothing);
    });

    testWidgets('開いたまま日付が変わると、休業日の範囲を求め直す（昨日の休業日を「臨時休業」に出し続けない）', (
      tester,
    ) async {
      // 日本時間 2026-11-12 23:50。範囲は 12 日〜12 月 12 日。
      final app = await _openShop(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {_today, _nov25, _dec13},
        ),
        now: DateTime.utc(2026, 11, 12, 14, 50),
      );
      expect(
        _text(tester, ShopKeys.temporaryClosures),
        '11月12日（木）\n11月25日（水）',
      );

      // 日本時間 11-13 0:00 を過ぎた。範囲は 13 日〜12 月 13 日になる。
      app.clock.current = DateTime.utc(2026, 11, 12, 15, 0, 1);
      await tester.pump(const Duration(minutes: 10));
      await tester.pumpAndSettle();

      expect(
        _text(tester, ShopKeys.temporaryClosures),
        '11月25日（水）\n12月13日（日）',
      );
    });

    testWidgets('前面に戻ったとき、日付が変わっていたら、タイマーを待たずに休業日の範囲を求め直す（#229）', (
      tester,
    ) async {
      // 日本時間 2026-11-12 23:50。範囲は 12 日〜12 月 12 日。
      final app = await _openShop(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {_today, _nov25, _dec13},
        ),
        now: DateTime.utc(2026, 11, 12, 14, 50),
      );
      expect(
        _text(tester, ShopKeys.temporaryClosures),
        '11月12日（木）\n11月25日（水）',
      );

      // スリープ中にタイマーが進まず、日本時間 11-13 0:30 になっていた。
      app.clock.current = DateTime.utc(2026, 11, 12, 15, 30);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(
        _text(tester, ShopKeys.temporaryClosures),
        '11月25日（水）\n12月13日（日）',
      );
    });

    testWidgets('最終受付の注記は、公開中のいちばん短いメニューの所要時間から求める', (tester) async {
      await _openShop(
        tester,
        menus: FakeMenuRepository(
          menus: [
            _menu('a', 90),
            _menu('b', 60),
            // 非公開のメニューは、お客さんが予約できないので数えない。
            _menu('c', 30, isPublished: false),
          ],
        ),
      );

      expect(
        _text(tester, ShopKeys.hours),
        '火・水・木・金・土・日　10:00〜19:00\n（最終受付は終了60分前）',
      );
    });

    testWidgets('メニューの所要時間が変わると、最終受付の注記も変わる', (tester) async {
      final menus = FakeMenuRepository();
      await _openShop(tester, menus: menus);
      expect(_text(tester, ShopKeys.hours), endsWith('（最終受付は終了30分前）'));

      menus.all.emit([_menu('a', 120)]);
      await tester.pumpAndSettle();

      expect(_text(tester, ShopKeys.hours), endsWith('（最終受付は終了120分前）'));
    });

    testWidgets('公開中のメニューがないときは、最終受付の注記を出さない', (tester) async {
      await _openShop(
        tester,
        menus: FakeMenuRepository(menus: [_menu('a', 60, isPublished: false)]),
      );

      expect(_text(tester, ShopKeys.hours), '火・水・木・金・土・日　10:00〜19:00');
    });

    testWidgets('メニューを読めないときは、最終受付の注記を出さない（営業時間は出す）', (tester) async {
      final menus = FakeMenuRepository();
      menus.all.error = Exception('offline');
      await _openShop(tester, menus: menus);

      expect(_text(tester, ShopKeys.hours), '火・水・木・金・土・日　10:00〜19:00');
    });

    testWidgets('予約枠の間隔が 60 分のときは、最終受付の注記を出さない（#132）', (tester) async {
      await _openShop(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          rules: const BookingRules(slotIntervalMinutes: 60),
        ),
      );

      expect(_text(tester, ShopKeys.hours), '火・水・木・金・土・日　10:00〜19:00');
    });

    testWidgets('予約枠の間隔を 30 分から 60 分に変えると、最終受付の注記が消える', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      await _openShop(tester, storeSettings: storeSettings);
      expect(_text(tester, ShopKeys.hours), endsWith('（最終受付は終了30分前）'));

      storeSettings.bookingRules.emit(
        const BookingRules(slotIntervalMinutes: 60),
      );
      await tester.pumpAndSettle();

      expect(_text(tester, ShopKeys.hours), '火・水・木・金・土・日　10:00〜19:00');
    });

    testWidgets('予約の決まりを読めないときは、最終受付の注記を出さない（営業時間は出す）', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.bookingRules.error = Exception('offline');
      await _openShop(tester, storeSettings: storeSettings);

      expect(_text(tester, ShopKeys.hours), '火・水・木・金・土・日　10:00〜19:00');
    });

    testWidgets('電話番号は ARB の店舗の電話番号', (tester) async {
      await _openShop(tester);

      expect(_text(tester, ShopKeys.phoneNumber), '00-0000-0000');
    });

    testWidgets('住所は予約詳細と同じ架空の住所、アクセス・駐車場はデザイン案の置き場の文字（仮の表示）', (
      tester,
    ) async {
      await _openShop(tester);

      expect(_text(tester, ShopKeys.address), '東京都架空区みどり町 1-2-3 さくらビル 2F');
      expect(_text(tester, ShopKeys.access), '[最寄り駅から徒歩◯分]');
      expect(_text(tester, ShopKeys.parking), '[◯台・店舗前]');
      // 欄の並びはデザイン案のとおり（営業時間・定休日のあと、住所・アクセス・駐車場・電話番号）。
      final tops = [
        ShopKeys.hours,
        ShopKeys.address,
        ShopKeys.access,
        ShopKeys.parking,
        ShopKeys.phoneNumber,
      ].map((key) => tester.getRect(find.byKey(key)).top).toList();
      expect(tops, orderedEquals([...tops]..sort()));
    });

    testWidgets('欄の下に、地図・院長紹介・院内の様子の仮の表示を出す（押しても何も起きない、ただの表示）', (
      tester,
    ) async {
      await _openShop(tester);

      await tester.ensureVisible(find.byKey(ShopKeys.interior));
      await tester.pumpAndSettle();
      expect(find.text('地図'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(ShopKeys.mapPlaceholder),
          matching: find.text('地図（Googleマップ埋め込み）'),
        ),
        findsOneWidget,
      );
      expect(find.text('院長紹介'), findsOneWidget);
      for (final text in ['院長写真', '院長', '[院長名]', '[保有資格・経歴・ひとことメッセージ]']) {
        expect(
          find.descendant(
            of: find.byKey(ShopKeys.director),
            matching: find.text(text),
          ),
          findsOneWidget,
          reason: text,
        );
      }
      // 地図は電話番号の欄の下、院長紹介は地図の下。
      expect(
        tester.getRect(find.byKey(ShopKeys.mapPlaceholder)).top,
        greaterThan(tester.getRect(find.byKey(ShopKeys.phoneNumber)).bottom),
      );
      expect(
        tester.getRect(find.byKey(ShopKeys.director)).top,
        greaterThan(tester.getRect(find.byKey(ShopKeys.mapPlaceholder)).bottom),
      );
      expect(find.text('院内の様子'), findsOneWidget);
      final tiles = [
        for (final text in ['施術室', '待合スペース', '外観'])
          find.descendant(
            of: find.byKey(ShopKeys.interior),
            matching: find.text(text),
          ),
      ];
      for (final tile in tiles) {
        expect(tile, findsOneWidget);
      }
      // 院内の様子は院長紹介の下で、3 つの枠を左から横に並べる。
      expect(
        tester.getRect(find.byKey(ShopKeys.interior)).top,
        greaterThan(tester.getRect(find.byKey(ShopKeys.director)).bottom),
      );
      final centers = [for (final t in tiles) tester.getCenter(t)];
      expect(centers[0].dx, lessThan(centers[1].dx));
      expect(centers[1].dx, lessThan(centers[2].dx));
      expect(centers[0].dy, moreOrLessEquals(centers[2].dy, epsilon: 1));
      // 押せる部品にしない。
      for (final key in [
        ShopKeys.mapPlaceholder,
        ShopKeys.director,
        ShopKeys.interior,
      ]) {
        expect(
          find.descendant(
            of: find.byKey(key),
            matching: find.byWidgetPredicate(
              (w) => w is InkWell || w is GestureDetector,
            ),
          ),
          findsNothing,
        );
      }
    });
  });

  group('読み込み中・失敗', () {
    testWidgets('営業時間の読み込み中は、その部分に進行表示を出す（店名・ボタン・電話番号は出す）', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.businessHours.hold = true;
      await _openShop(tester, storeSettings: storeSettings, settle: false);

      expect(_inHours(find.byKey(AsyncSectionKeys.loading)), findsOneWidget);
      expect(find.byKey(ShopKeys.hours), findsNothing);
      expect(find.text('ななかまど整体'), findsOneWidget);
      expect(find.byKey(ShopKeys.call), findsOneWidget);
      expect(find.byKey(ShopKeys.reserve), findsOneWidget);
      expect(find.byKey(ShopKeys.phoneNumber), findsOneWidget);

      storeSettings.businessHours.release();
      await tester.pumpAndSettle();
      expect(find.byKey(AsyncSectionKeys.loading), findsNothing);
      expect(find.byKey(ShopKeys.hours), findsOneWidget);
    });

    testWidgets('休業日の読み込み中も、その部分を読み込み中にする', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.closed.hold = true;
      await _openShop(tester, storeSettings: storeSettings, settle: false);

      expect(_inHours(find.byKey(AsyncSectionKeys.loading)), findsOneWidget);

      storeSettings.closed.release();
      await tester.pumpAndSettle();
      expect(find.byKey(ShopKeys.hours), findsOneWidget);
    });

    testWidgets('営業時間の読み込みに失敗したら「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.businessHours.error = Exception('offline');
      final app = await _openShop(tester, storeSettings: storeSettings);

      expect(_inHours(find.text('読み込めませんでした')), findsOneWidget);
      expect(find.byKey(ShopKeys.hours), findsNothing);
      expect(find.byKey(ShopKeys.phoneNumber), findsOneWidget);

      storeSettings.businessHours.error = null;
      final listened = storeSettings.businessHours.listenCount;
      final retry = _inHours(find.byKey(AsyncSectionKeys.retry));
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(find.text('読み込めませんでした'), findsNothing);
      expect(_text(tester, ShopKeys.closedWeekdays), '月曜日');
      expect(storeSettings.businessHours.listenCount, listened + 1);
      expect(app.location, '/shop');
    });

    testWidgets('営業時間と予約の決まりの読み込みに失敗したあと、再試行で最終受付の注記も戻る', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.businessHours.error = Exception('offline');
      storeSettings.bookingRules.error = Exception('offline');
      await _openShop(tester, storeSettings: storeSettings);

      expect(_inHours(find.text('読み込めませんでした')), findsOneWidget);

      storeSettings.businessHours.error = null;
      storeSettings.bookingRules.error = null;
      final retry = _inHours(find.byKey(AsyncSectionKeys.retry));
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(
        _text(tester, ShopKeys.hours),
        '火・水・木・金・土・日　10:00〜19:00\n（最終受付は終了30分前）',
      );
    });

    testWidgets('休業日の読み込みに失敗したときも「読み込めませんでした」を出し、再試行で読み直す', (tester) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25});
      storeSettings.closed.error = Exception('offline');
      await _openShop(tester, storeSettings: storeSettings);

      expect(_inHours(find.text('読み込めませんでした')), findsOneWidget);

      storeSettings.closed.error = null;
      final retry = _inHours(find.byKey(AsyncSectionKeys.retry));
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(_text(tester, ShopKeys.temporaryClosures), '11月25日（水）');
    });
  });

  group('ボタン', () {
    testWidgets('「電話する」を押すと、tel: の URL でリンクを開く処理を呼ぶ', (tester) async {
      final app = await _openShop(tester);

      await app.tap(ShopKeys.call);

      expect(app.urlOpener.opened, [Uri.parse('tel:0000000000')]);
      expect(app.location, '/shop');
    });

    testWidgets('電話をかけるアプリを開けなかったときは、記録だけをして画面はそのまま', (tester) async {
      final app = await _openShop(tester);
      app.urlOpener.error = Exception('no app');

      await app.tap(ShopKeys.call);

      expect(app.logger.errors, isNotEmpty);
      expect(app.location, '/shop');
    });

    testWidgets('「予約する」を押すと、メニュー選択に進み、下のタブは「予約する」を選んだ状態になる', (tester) async {
      final app = await _openShop(tester);

      await app.tap(ShopKeys.reserve);

      expect(app.location, '/reserve');
      expect(find.byType(MenuSelectionPage), findsOneWidget);
      expect(tester.widget<AppTabBar>(find.byType(AppTabBar)).selectedIndex, 1);
    });

    testWidgets('「予約する」で進むと、前に選んでいたメニューは外れ、メニュー選択からやり直す', (tester) async {
      final app = await _openShop(tester);
      app.container
          .read(reservationFlowProvider.notifier)
          .selectMenu(seedMenus.first);

      await app.tap(ShopKeys.reserve);

      expect(app.location, '/reserve');
      expect(app.container.read(reservationFlowProvider).menu, isNull);
    });
  });

  testWidgets('文字の大きさ 2.0 でも、はみ出さず、いちばん下（院内の様子）までスクロールして見られる', (tester) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _customer),
      textScale: 2,
    );
    await app.open('/shop');

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(ShopKeys.interior));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final interior = tester.getRect(find.byKey(ShopKeys.interior));
    expect(
      interior.bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(AppTabBar)).top),
    );
  });

  testWidgets('読み上げ: 地図・写真の代わりの枠は読まず、院長紹介の文字は 1 つにまとめて読む', (tester) async {
    final semantics = tester.ensureSemantics();
    await _openShop(tester);
    await tester.ensureVisible(find.byKey(ShopKeys.interior));
    await tester.pumpAndSettle();

    for (final label in ['地図（Googleマップ埋め込み）', '院長写真', '施術室', '待合スペース', '外観']) {
      expect(find.bySemanticsLabel(label), findsNothing, reason: label);
    }
    final director = tester.getSemantics(find.text('[院長名]'));
    expect(
      director.label,
      allOf(
        // 役職の「院長」が先頭（[院長名] の「院長」と見分けるため、頭で確かめる）。
        startsWith('院長\n'),
        contains('[院長名]'),
        contains('[保有資格・経歴・ひとことメッセージ]'),
      ),
    );
    expect(director.label, isNot(contains('院長写真')));
    // 見出しは読む。
    for (final heading in ['地図', '院長紹介', '院内の様子']) {
      expect(find.bySemanticsLabel(heading), findsOneWidget, reason: heading);
    }
    semantics.dispose();
  });

  testWidgets('いちばん下までスクロールすると、院内の様子と下のタブの間に、ほかの画面より広い余白（48）がある', (
    tester,
  ) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _customer),
    );
    await app.open('/shop');

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -3000),
    );
    await tester.pumpAndSettle();

    final gap =
        tester.getRect(find.byType(AppTabBar)).top -
        tester.getRect(find.byKey(ShopKeys.interior)).bottom;
    expect(gap, ShopSizes.pageBottomPadding);
    expect(gap, greaterThan(AppSizes.pagePadding.bottom));
  });

  testWidgets('下のタブのない画面で使っても、いちばん下（院内の様子）が MediaQuery の下の余白に入らない（#97）', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const bottomInset = 34.0;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              padding: const EdgeInsets.only(bottom: bottomInset),
            ),
            child: child!,
          ),
          home: Material(
            child: ShopInfoView(
              // 画面より高い欄にして、スクロールさせる。
              hoursSection: const SizedBox(height: 1000),
              onReserve: () {},
              onCall: (_) {},
            ),
          ),
        ),
      ),
    );

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();

    final card = tester.getRect(find.byKey(ShopKeys.interior));
    expect(card.bottom, 844 - bottomInset - ShopSizes.pageBottomPadding);
  });
}
