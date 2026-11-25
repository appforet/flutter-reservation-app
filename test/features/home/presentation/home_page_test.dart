import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_glass_tab_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_view.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fake_store_settings_repository.dart';

const _introduction =
    '肩こりや腰の重さなど、日々の不調をうかがいながら、一人ひとりに合わせた施術を行います。'
    '完全予約制で、待ち時間なくご案内します。';

const _customer = AuthUser(uid: 'c1', isAnonymous: true, displayName: 'ゲスト');

// 既定の今日は 2026-11-12（木）。30 日後は 12 月 12 日（土）。
const _today = JstDate(2026, 11, 12);
const _nov25 = JstDate(2026, 11, 25);
const _dec12 = JstDate(2026, 12, 12);
const _dec13 = JstDate(2026, 12, 13);

/// お客さんとしてログインした状態でアプリを起動する（最初の画面はホーム）。
Future<AppHarness> _openHome(
  WidgetTester tester, {
  FakeMenuRepository? menus,
  FakeStoreSettingsRepository? storeSettings,
  DateTime? now,
  Finder? waitFor,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _customer),
    menus: menus,
    storeSettings: storeSettings,
    now: now,
    settle: waitFor == null,
  );
  if (waitFor != null) {
    // 読み込み中のまま止めている部分の進行表示が回り続けるので、pumpAndSettle は
    // 使えない。ほかの部分の値が届いて [waitFor] が出るまで描き直す。
    await _pumpUntil(tester, waitFor);
  }
  return app;
}

/// [finder] が出るまで描き直す。出なければ失敗にする。
Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100; i++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 100));
  }
  fail('出るのを待ちましたが、出ませんでした: $finder');
}

Finder _inSection(Key section, Finder matching) =>
    find.descendant(of: find.byKey(section), matching: matching);

Finder _textIn(Key section, String text) =>
    _inSection(section, find.text(text));

/// 曜日の行の、営業時間の文字。
String _hoursOf(WidgetTester tester, int weekday) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.byKey(HomeKeys.hoursRow(weekday)),
        matching: find.byType(Text),
      ),
    )
    .last
    .data!;

List<String> _closedDayTexts(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    _inSection(HomeKeys.closedDays, find.byType(Text)),
  ))
    text.data!,
];

/// ホームの中身をいちばん下までスクロールする。
Future<void> _scrollToEnd(WidgetTester tester) async {
  await tester.drag(
    find.byType(SingleChildScrollView),
    const Offset(0, -5000),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('並びと文言', () {
    testWidgets('上から、店舗の紹介・メニュー・営業時間・アクセスの順に並び、上部バーの見出しは「ホーム」', (
      tester,
    ) async {
      final app = await _openHome(tester);

      expect(app.location, '/home');
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('ホーム')),
        findsOneWidget,
      );
      expect(
        find.byKey(AccountMenuButton.buttonKey),
        findsOneWidget,
        reason: '右上のメニュー（ログアウト）',
      );

      final ys = [
        for (final key in [
          HomeKeys.intro,
          HomeKeys.menuSection,
          HomeKeys.hoursSection,
          HomeKeys.access,
        ])
          tester.getTopLeft(find.byKey(key)).dy,
      ];
      expect(ys, orderedEquals([...ys]..sort()));
    });

    testWidgets('見出しの写真・店舗名・ひとことの紹介・紹介文を出す', (tester) async {
      await _openHome(tester);

      final photo = tester.widget<Image>(
        _inSection(HomeKeys.intro, find.byType(Image)),
      );
      expect(
        (photo.image as AssetImage).assetName,
        'assets/images/home/store.webp',
      );
      expect(find.bySemanticsLabel('施術室の写真'), findsOneWidget);
      for (final text in [
        'ななかまど整体',
        'からだの不調に、ていねいに向き合う整体院です',
        _introduction,
      ]) {
        expect(_textIn(HomeKeys.intro, text), findsOneWidget);
      }
    });

    testWidgets('メニューを、メニュー選択と同じ順に、画像・名前・所要時間・料金のカードで並べる', (tester) async {
      await _openHome(tester);

      expect(find.text('メニュー'), findsOneWidget);
      final ys = [
        for (final menu in seedMenus)
          tester.getTopLeft(find.byKey(HomeKeys.menuCard(menu.id))).dy,
      ];
      expect(ys, orderedEquals([...ys]..sort()));

      final card = find.byKey(HomeKeys.menuCard('zenshin-60'));
      for (final text in ['全身整体', '60分', '6,000円（税込）']) {
        expect(
          find.descendant(of: card, matching: find.text(text)),
          findsOneWidget,
        );
      }
      MenuImage imageOf(String menuId) => tester
          .widget<MenuImageView>(
            find.descendant(
              of: find.byKey(HomeKeys.menuCard(menuId)),
              matching: find.byType(MenuImageView),
            ),
          )
          .image;
      expect(imageOf('zenshin-60'), MenuImage.fullBody);
      expect(imageOf('kata-kubi-30'), MenuImage.shoulderNeck);
    });

    testWidgets('営業時間を月〜日の表で出し、営業しない曜日は「定休日」', (tester) async {
      await _openHome(tester);

      expect(find.text('営業時間'), findsOneWidget);
      expect(_hoursOf(tester, DateTime.monday), '定休日');
      for (
        var weekday = DateTime.tuesday;
        weekday <= DateTime.sunday;
        weekday++
      ) {
        expect(_hoursOf(tester, weekday), '10:00〜19:00');
      }
      final ys = [
        for (var weekday = 1; weekday <= 7; weekday++)
          tester.getTopLeft(find.byKey(HomeKeys.hoursRow(weekday))).dy,
      ];
      expect(ys, orderedEquals([...ys]..sort()), reason: '月曜から順に並ぶ');
      expect(
        find.descendant(
          of: find.byKey(HomeKeys.hoursRow(DateTime.monday)),
          matching: find.text('月'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('今日から 30 日後までの休業日を「11月25日（水）はお休みです」の形で 1 日 1 行で出す', (
      tester,
    ) async {
      await _openHome(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {_dec13, _nov25, _today, _dec12},
        ),
      );

      expect(_closedDayTexts(tester), [
        '11月12日（木）はお休みです',
        '11月25日（水）はお休みです',
        '12月12日（土）はお休みです',
      ]);
    });

    testWidgets('該当する休業日がないときは、休業日の行を出さない', (tester) async {
      await _openHome(
        tester,
        storeSettings: FakeStoreSettingsRepository(closedDates: {_dec13}),
      );

      expect(find.byKey(HomeKeys.hoursRow(DateTime.monday)), findsOneWidget);
      expect(find.byKey(HomeKeys.closedDays), findsNothing);
      expect(find.textContaining('はお休みです'), findsNothing);
    });

    testWidgets('アクセスに、住所・最寄り駅からの道のり・電話番号を出す', (tester) async {
      await _openHome(tester);

      for (final text in [
        'アクセス',
        '〒000-0000\n東京都架空区みどり町 1-2-3 さくらビル 2F',
        'みどり町駅 東口から徒歩 3 分。\n駅前の大通りを右へ進み、2 つ目の角です。',
        '00-0000-0000',
      ]) {
        expect(_textIn(HomeKeys.access, text), findsOneWidget);
      }
    });

    testWidgets('お知らせ・スタッフの紹介・口コミや評価・クーポン・地図・SNS へのリンクがない', (
      tester,
    ) async {
      await _openHome(tester);
      await _scrollToEnd(tester);

      for (final word in [
        'お知らせ',
        'スタッフ',
        '口コミ',
        '評価',
        'クーポン',
        '地図',
        'SNS',
        'Instagram',
        'LINE',
      ]) {
        expect(find.textContaining(word), findsNothing, reason: word);
      }
      expect(find.byIcon(Icons.map_outlined), findsNothing);
      expect(find.byIcon(Icons.star), findsNothing);
    });
  });

  group('読み込み中・失敗・メニューなし', () {
    testWidgets('メニューの読み込み中は、メニューの部分だけに進行表示を出す', (tester) async {
      final menus = FakeMenuRepository()..all.hold = true;
      await _openHome(
        tester,
        menus: menus,
        waitFor: find.byKey(HomeKeys.hoursRow(DateTime.monday)),
      );

      expect(
        _inSection(HomeKeys.menuSection, find.byKey(AsyncSectionKeys.loading)),
        findsOneWidget,
      );
      expect(_textIn(HomeKeys.intro, 'ななかまど整体'), findsOneWidget);
      expect(find.byKey(HomeKeys.hoursRow(DateTime.monday)), findsOneWidget);
      expect(find.byKey(HomeKeys.phoneLink), findsOneWidget);

      menus.all.release();
      await tester.pumpAndSettle();
      expect(find.byKey(AsyncSectionKeys.loading), findsNothing);
      expect(find.byKey(HomeKeys.menuCard('zenshin-60')), findsOneWidget);
    });

    testWidgets('営業時間の読み込み中は、営業時間の部分だけに進行表示を出す（写真・紹介・アクセスは出す）', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25});
      storeSettings.businessHours.hold = true;
      await _openHome(
        tester,
        storeSettings: storeSettings,
        waitFor: find.byKey(HomeKeys.menuCard('zenshin-60')),
      );

      expect(
        _inSection(HomeKeys.hoursSection, find.byKey(AsyncSectionKeys.loading)),
        findsOneWidget,
      );
      expect(find.byKey(HomeKeys.hoursRow(DateTime.monday)), findsNothing);
      expect(find.byKey(HomeKeys.closedDays), findsNothing);
      expect(find.bySemanticsLabel('施術室の写真'), findsOneWidget);
      expect(_textIn(HomeKeys.intro, 'ななかまど整体'), findsOneWidget);
      expect(find.byKey(HomeKeys.menuCard('zenshin-60')), findsOneWidget);
      expect(find.byKey(HomeKeys.phoneLink), findsOneWidget);

      storeSettings.businessHours.release();
      await tester.pumpAndSettle();
      expect(find.byKey(AsyncSectionKeys.loading), findsNothing);
      expect(_closedDayTexts(tester), ['11月25日（水）はお休みです']);
    });

    testWidgets('休業日の読み込み中も、営業時間の部分を読み込み中にする', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.closed.hold = true;
      await _openHome(
        tester,
        storeSettings: storeSettings,
        waitFor: find.byKey(HomeKeys.menuCard('zenshin-60')),
      );

      expect(
        _inSection(HomeKeys.hoursSection, find.byKey(AsyncSectionKeys.loading)),
        findsOneWidget,
      );

      storeSettings.closed.release();
      await tester.pumpAndSettle();
      expect(find.byKey(HomeKeys.hoursRow(DateTime.monday)), findsOneWidget);
    });

    testWidgets('メニューの読み込みに失敗したら、メニューの部分に「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final menus = FakeMenuRepository();
      menus.all.error = Exception('offline');
      final app = await _openHome(tester, menus: menus);

      expect(_textIn(HomeKeys.menuSection, '読み込めませんでした'), findsOneWidget);
      expect(_textIn(HomeKeys.hoursSection, '読み込めませんでした'), findsNothing);
      expect(find.byKey(HomeKeys.hoursRow(DateTime.monday)), findsOneWidget);
      expect(_textIn(HomeKeys.intro, 'ななかまど整体'), findsOneWidget);

      menus.all.error = null;
      final listened = menus.all.listenCount;
      await tester.tap(
        _inSection(HomeKeys.menuSection, find.byKey(AsyncSectionKeys.retry)),
      );
      await tester.pumpAndSettle();

      expect(find.text('読み込めませんでした'), findsNothing);
      expect(find.byKey(HomeKeys.menuCard('zenshin-60')), findsOneWidget);
      expect(menus.all.listenCount, listened + 1);
      expect(app.location, '/home');
    });

    testWidgets('営業時間の読み込みに失敗したら、営業時間の部分に「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25});
      storeSettings.businessHours.error = Exception('offline');
      await _openHome(tester, storeSettings: storeSettings);

      expect(_textIn(HomeKeys.hoursSection, '読み込めませんでした'), findsOneWidget);
      expect(_textIn(HomeKeys.menuSection, '読み込めませんでした'), findsNothing);
      expect(find.byKey(HomeKeys.menuCard('zenshin-60')), findsOneWidget);

      storeSettings.businessHours.error = null;
      final listened = storeSettings.businessHours.listenCount;
      final retry = _inSection(
        HomeKeys.hoursSection,
        find.byKey(AsyncSectionKeys.retry),
      );
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(find.text('読み込めませんでした'), findsNothing);
      expect(_hoursOf(tester, DateTime.monday), '定休日');
      expect(_closedDayTexts(tester), ['11月25日（水）はお休みです']);
      expect(storeSettings.businessHours.listenCount, listened + 1);
    });

    testWidgets('休業日の読み込みに失敗したときも、営業時間の部分に「読み込めませんでした」を出し、再試行で読み直す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25});
      storeSettings.closed.error = Exception('offline');
      await _openHome(tester, storeSettings: storeSettings);

      expect(_textIn(HomeKeys.hoursSection, '読み込めませんでした'), findsOneWidget);

      storeSettings.closed.error = null;
      final retry = _inSection(
        HomeKeys.hoursSection,
        find.byKey(AsyncSectionKeys.retry),
      );
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(_closedDayTexts(tester), ['11月25日（水）はお休みです']);
    });

    testWidgets('公開中のメニューが 1 つもないときは「現在予約できるメニューはありません」', (tester) async {
      await _openHome(tester, menus: FakeMenuRepository(menus: const []));

      expect(
        _textIn(HomeKeys.menuSection, '現在予約できるメニューはありません'),
        findsOneWidget,
      );
      expect(find.byKey(HomeKeys.noMenus), findsOneWidget);
    });
  });

  group('開いている間の変更', () {
    testWidgets('開いたまま日付が変わると、休業日の範囲を求め直す（昨日の休業日を出し続けない）', (
      tester,
    ) async {
      // 日本時間 2026-11-12 23:50。範囲は 12 日〜12 月 12 日。
      final app = await _openHome(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {_today, _nov25, _dec13},
        ),
        now: DateTime.utc(2026, 11, 12, 14, 50),
      );
      expect(_closedDayTexts(tester), [
        '11月12日（木）はお休みです',
        '11月25日（水）はお休みです',
      ]);

      // 日本時間 11-13 0:00 を過ぎた。範囲は 13 日〜12 月 13 日になる。
      app.clock.current = DateTime.utc(2026, 11, 12, 15, 0, 1);
      await tester.pump(const Duration(minutes: 10));
      await tester.pumpAndSettle();

      expect(_closedDayTexts(tester), [
        '11月25日（水）はお休みです',
        '12月13日（日）はお休みです',
      ]);
    });

    testWidgets('メニューが変わると、表示も変わる', (tester) async {
      final menus = FakeMenuRepository();
      await _openHome(tester, menus: menus);

      menus.all.emit([
        seedMenus.first.copyWith(priceYen: 6500),
        const Menu(
          id: 'koshi-60',
          name: '腰の集中ケア',
          durationMinutes: 60,
          priceYen: 6000,
          isPublished: true,
          imageKey: 'lower_back',
        ),
      ]);
      await tester.pumpAndSettle();

      expect(find.text('6,500円（税込）'), findsOneWidget);
      expect(find.byKey(HomeKeys.menuCard('koshi-60')), findsOneWidget);
      expect(find.byKey(HomeKeys.menuCard('kata-kubi-30')), findsNothing);

      menus.all.emit(const []);
      await tester.pumpAndSettle();
      expect(find.byKey(HomeKeys.noMenus), findsOneWidget);
    });

    testWidgets('営業時間と休業日が変わると、表示も変わる', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      await _openHome(tester, storeSettings: storeSettings);
      expect(find.byKey(HomeKeys.closedDays), findsNothing);

      storeSettings.businessHours.emit(
        BusinessHours(
          byWeekday: {
            ...seedBusinessHours.byWeekday,
            DateTime.tuesday: DayHours.defaultClosed,
            DateTime.saturday: const DayHours(
              isOpen: true,
              openTime: JstTime(9, 30),
              closeTime: JstTime(17, 0),
            ),
          },
        ),
      );
      storeSettings.closed.emit({_nov25});
      await tester.pumpAndSettle();

      expect(_hoursOf(tester, DateTime.tuesday), '定休日');
      expect(_hoursOf(tester, DateTime.saturday), '9:30〜17:00');
      expect(_closedDayTexts(tester), ['11月25日（水）はお休みです']);
      expect(find.byKey(AsyncSectionKeys.loading), findsNothing);

      storeSettings.closed.emit({});
      await tester.pumpAndSettle();
      expect(find.byKey(HomeKeys.closedDays), findsNothing);
    });
  });

  group('画面の移動', () {
    testWidgets('浮いた「予約する」ボタンで、「予約する」タブのメニュー選択に進む', (tester) async {
      final app = await _openHome(tester);

      await app.tap(HomeKeys.reserveButton);

      expect(app.location, '/reserve');
      expect(find.byType(MenuSelectionPage), findsOneWidget);
      expect(find.byType(HomePage), findsNothing);
      final bar = tester.widget<AppGlassTabBar>(find.byType(AppGlassTabBar));
      expect(bar.selectedIndex, 1, reason: '「予約する」タブを選んだ状態');
      expect(
        find.byKey(HomeKeys.reserveButton),
        findsNothing,
        reason: 'ホームだけに置く',
      );
    });

    testWidgets('浮いた「予約する」ボタンでは、前に選んでいたメニューを外し、メニュー選択からやり直す', (
      tester,
    ) async {
      final app = await _openHome(tester);
      app.container
          .read(reservationFlowProvider.notifier)
          .selectMenu(seedMenus.first);

      await app.tap(HomeKeys.reserveButton);

      expect(app.container.read(reservationFlowProvider).menu, isNull);
    });

    testWidgets('メニューのカードを押すと、そのメニューを選んだ状態で「予約する」タブの日時選択が開き、「戻る」でメニュー選択に戻る', (
      tester,
    ) async {
      final app = await _openHome(tester);

      await app.tap(HomeKeys.menuCard('kata-kubi-30'));

      expect(app.location, '/reserve/datetime');
      expect(find.byType(DatetimeSelectionPage), findsOneWidget);
      expect(
        app.container.read(reservationFlowProvider).menu?.id,
        'kata-kubi-30',
      );
      expect(
        find.text('肩・首集中ケア（30分）'),
        findsOneWidget,
        reason: '選んだメニューの欄',
      );
      final bar = tester.widget<AppGlassTabBar>(find.byType(AppGlassTabBar));
      expect(bar.selectedIndex, 1, reason: '「予約する」タブに切り替わる');

      await tester.tap(find.byKey(AppTopBarKeys.back));
      await tester.pumpAndSettle();

      expect(app.location, '/reserve');
      expect(find.byType(MenuSelectionPage), findsOneWidget);
      expect(find.byType(HomePage), findsNothing, reason: 'ホームには戻らない');
    });

    testWidgets('メニューのカードを押すと、前に選んでいた日時は外れる', (tester) async {
      final app = await _openHome(tester);
      app.container.read(reservationFlowProvider.notifier)
        ..selectMenu(seedMenus.first)
        ..selectStartAt(DateTime.utc(2026, 11, 13, 1));

      await app.tap(HomeKeys.menuCard('zenshin-60'));

      final draft = app.container.read(reservationFlowProvider);
      expect(draft.menu?.id, 'zenshin-60');
      expect(draft.startAt, isNull);
    });

    testWidgets('電話番号を押すと、tel: の URL でリンクを開く処理を呼ぶ', (tester) async {
      final app = await _openHome(tester);

      await app.tap(HomeKeys.phoneLink);

      expect(app.urlOpener.opened, [Uri.parse('tel:0000000000')]);
      expect(app.location, '/home');
    });

    testWidgets('電話をかけるアプリを開けなかったときは、記録だけをして画面はそのまま', (tester) async {
      final app = await _openHome(tester);
      app.urlOpener.error = Exception('no app');

      await app.tap(HomeKeys.phoneLink);

      expect(app.logger.errors, isNotEmpty);
      expect(app.location, '/home');
    });
  });

  group('浮いた「予約する」ボタンの位置', () {
    testWidgets('タブバーと重ならず、中身を最後の行までスクロールして見られる', (tester) async {
      await _openHome(tester);

      final button = tester.getRect(find.byKey(HomeKeys.reserveButton));
      final tabBar = tester.getRect(find.byType(AppGlassTabBar));
      expect(button.bottom, lessThanOrEqualTo(tabBar.top));
      expect(button.right, lessThan(390), reason: '右下に置く');
      expect(button.center.dx, greaterThan(195));

      await _scrollToEnd(tester);
      final phone = tester.getRect(find.byKey(HomeKeys.phoneLink));
      expect(phone.bottom, lessThanOrEqualTo(button.top), reason: '最後の行が隠れない');
      expect(
        button.top - phone.bottom,
        lessThan(56),
        reason: 'ホームの余白と外枠が渡す余白が二重になって、下に大きな空きができない',
      );
    });
  });
}
