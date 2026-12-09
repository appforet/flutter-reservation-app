import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_tab_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/welcome_page.dart';
import 'package:reservation_app/features/home/domain/weekly_hours.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/home/presentation/shop_page.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_store_settings_repository.dart';

// 既定の今日は 2026-11-12（木）。
const _today = JstDate(2026, 11, 12);
const _nov25 = JstDate(2026, 11, 25);
const _dec13 = JstDate(2026, 12, 13);

/// ログインしないで起動し、ようこその「登録せずにお店の情報を見る」で
/// ログインしていない人のお店の画面（`/welcome/shop`）を開く。
Future<AppHarness> _openWelcomeShop(
  WidgetTester tester, {
  FakeStoreSettingsRepository? storeSettings,
  DateTime? now,
}) async {
  final app = await AppHarness.pump(
    tester,
    storeSettings: storeSettings,
    now: now,
  );
  await app.tap(WelcomeKeys.shop);
  expect(app.location, '/welcome/shop');
  return app;
}

String? _text(WidgetTester tester, Key key) =>
    tester.widget<Text>(find.byKey(key)).data;

Finder _inHours(Finder matching) =>
    find.descendant(of: find.byKey(ShopKeys.hoursSection), matching: matching);

void main() {
  testWidgets('上部のバーに「お店情報」と戻るを出し、下のタブは出さない', (tester) async {
    await _openWelcomeShop(tester);

    expect(find.byType(WelcomeShopPage), findsOneWidget);
    expect(find.text('お店情報'), findsOneWidget);
    expect(find.text('ななかまど整体'), findsOneWidget);
    expect(find.byKey(AppTopBarKeys.back), findsOneWidget);
    expect(find.byType(AppTabBar), findsNothing);
  });

  testWidgets('戻るで、ようこそに戻る', (tester) async {
    final app = await _openWelcomeShop(tester);

    await app.tap(AppTopBarKeys.back);

    expect(app.location, '/welcome');
    expect(find.byType(WelcomePage), findsOneWidget);
  });

  testWidgets('URL で直接開いたときも、戻るでようこそに戻る', (tester) async {
    final app = await AppHarness.pump(tester);
    await app.open('/welcome/shop');

    await app.tap(AppTopBarKeys.back);

    expect(app.location, '/welcome');
  });

  testWidgets('「予約する」でログイン画面に進み、ログイン画面の戻るでお店の画面に戻る', (tester) async {
    final app = await _openWelcomeShop(tester);

    await app.tap(ShopKeys.reserve);

    expect(app.location, '/login');
    expect(find.byType(LoginPage), findsOneWidget);

    await app.tap(LoginPage.backKey);

    expect(app.location, '/welcome/shop');
  });

  testWidgets('「電話する」は、ログインしていなくても tel: の URL を開く', (tester) async {
    final app = await _openWelcomeShop(tester);

    await app.tap(ShopKeys.call);

    expect(app.urlOpener.opened, [Uri.parse('tel:0000000000')]);
    expect(app.location, '/welcome/shop');
  });

  group('営業時間・休業日（#87 要件 25）', () {
    testWidgets('読めたときは、偽物のリポジトリの営業時間・定休日・臨時休業を出す', (tester) async {
      await _openWelcomeShop(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          hours: BusinessHours(
            byWeekday: {
              for (
                var weekday = DateTime.monday;
                weekday <= DateTime.sunday;
                weekday++
              )
                weekday: weekday == DateTime.wednesday
                    ? DayHours.defaultClosed
                    : const DayHours(
                        isOpen: true,
                        openTime: JstTime(9, 0),
                        closeTime: JstTime(18, 0),
                      ),
            },
          ),
          closedDates: {_nov25},
        ),
      );

      expect(
        _text(tester, ShopKeys.hours),
        '月・火・木・金・土・日　9:00〜18:00',
      );
      expect(_text(tester, ShopKeys.closedWeekdays), '水曜日');
      expect(_text(tester, ShopKeys.temporaryClosures), '11月25日（水）');
    });

    testWidgets('前面に戻ったとき、日付が変わっていたら、タイマーを待たずに休業日の範囲を求め直す（#229）', (
      tester,
    ) async {
      // 日本時間 2026-11-12 23:50。範囲は 12 日〜12 月 12 日。
      final app = await _openWelcomeShop(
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

    testWidgets('ログインしていない人はメニューを読めないので、最終受付の注記は出さない', (tester) async {
      final app = await _openWelcomeShop(tester);

      expect(_text(tester, ShopKeys.hours), isNot(contains('最終受付')));
      expect(app.menus.all.listenCount, 0);
    });

    for (final (name, fail)
        in <(String, void Function(FakeStoreSettingsRepository))>[
          (
            '営業時間',
            (repository) =>
                repository.businessHours.error = Exception('permission-denied'),
          ),
          (
            '休業日',
            (repository) =>
                repository.closed.error = Exception('permission-denied'),
          ),
        ]) {
      testWidgets('$nameを読めないときは、エラーと再試行を出さず、固定の文言を出す', (tester) async {
        final storeSettings = FakeStoreSettingsRepository(
          closedDates: {_nov25},
        );
        fail(storeSettings);
        await _openWelcomeShop(tester, storeSettings: storeSettings);

        expect(_text(tester, ShopKeys.hours), '火・水・木・金・土・日　10:00〜19:00');
        expect(_text(tester, ShopKeys.closedWeekdays), '月曜日');
        expect(find.byKey(ShopKeys.temporaryClosures), findsNothing);
        expect(_inHours(find.text('読み込めませんでした')), findsNothing);
        expect(_inHours(find.byKey(AsyncSectionKeys.retry)), findsNothing);
      });
    }

    for (final (name, fail)
        in <(String, void Function(FakeStoreSettingsRepository))>[
          (
            '営業時間',
            (repository) =>
                repository.businessHours.emitError(Exception('offline')),
          ),
          (
            '休業日',
            (repository) => repository.closed.emitError(Exception('offline')),
          ),
        ]) {
      testWidgets('一度読めたあとに$nameの購読が失敗しても、読めていた営業時間を出し続ける（固定の文言で上書きしない）', (
        tester,
      ) async {
        final storeSettings = FakeStoreSettingsRepository(
          hours: BusinessHours(
            byWeekday: {
              for (
                var weekday = DateTime.monday;
                weekday <= DateTime.sunday;
                weekday++
              )
                weekday: const DayHours(
                  isOpen: true,
                  openTime: JstTime(9, 0),
                  closeTime: JstTime(18, 0),
                ),
            },
          ),
          closedDates: {_nov25},
        );
        await _openWelcomeShop(tester, storeSettings: storeSettings);
        expect(_text(tester, ShopKeys.hours), '月・火・水・木・金・土・日　9:00〜18:00');

        fail(storeSettings);
        await tester.pumpAndSettle();

        expect(_text(tester, ShopKeys.hours), '月・火・水・木・金・土・日　9:00〜18:00');
        expect(_text(tester, ShopKeys.closedWeekdays), 'なし');
        expect(_text(tester, ShopKeys.temporaryClosures), '11月25日（水）');
        expect(_inHours(find.text('読み込めませんでした')), findsNothing);
      });
    }

    testWidgets('読み込み中は、その部分に進行表示を出す', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.businessHours.hold = true;
      await AppHarness.pump(tester, storeSettings: storeSettings);
      await tester.tap(find.byKey(WelcomeKeys.shop));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(_inHours(find.byKey(AsyncSectionKeys.loading)), findsOneWidget);
      expect(find.byKey(ShopKeys.hours), findsNothing);
    });

    testWidgets('固定の文言は、初期データの営業時間を読めたときの表示と同じ', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Material(
            child: Column(
              children: [
                KeyedSubtree(
                  key: const Key('seed'),
                  child: ShopHoursRows(
                    hours: WeeklyHours.of(seedBusinessHours),
                  ),
                ),
                const KeyedSubtree(
                  key: Key('fallback'),
                  child: ShopFallbackHoursRows(),
                ),
              ],
            ),
          ),
        ),
      );

      String? textIn(String parent, Key key) => tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(Key(parent)),
              matching: find.byKey(key),
            ),
          )
          .data;
      for (final key in [ShopKeys.hours, ShopKeys.closedWeekdays]) {
        expect(textIn('fallback', key), textIn('seed', key), reason: '$key');
      }
    });
  });

  testWidgets('読めなかったあとにログインしても、ホームは失敗を引き継がず、営業時間を読み直す', (tester) async {
    final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25});
    storeSettings.businessHours.error = Exception('permission-denied');
    storeSettings.closed.error = Exception('permission-denied');
    final app = await _openWelcomeShop(tester, storeSettings: storeSettings);
    expect(_text(tester, ShopKeys.closedWeekdays), '月曜日');

    // ログインすると読めるようになる（今の本番のルール）。
    storeSettings.businessHours.error = null;
    storeSettings.closed.error = null;
    await app.tap(ShopKeys.reserve);
    await app.tap(LoginPage.tryAsCustomerKey);

    expect(app.location, '/home');
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.text('読み込めませんでした'), findsNothing);
  });

  testWidgets('文字の大きさ 2.0 でも、はみ出さず、いちばん下（院内の様子）までスクロールして見られる', (tester) async {
    final app = await AppHarness.pump(tester, textScale: 2);
    await app.open('/welcome/shop');

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(ShopKeys.interior));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byKey(ShopKeys.interior)).bottom,
      lessThanOrEqualTo(844),
    );
  });

  testWidgets('ログインしていない人のお店にも、住所・アクセス・駐車場と、地図・院長紹介・院内の様子の仮の表示を出す', (
    tester,
  ) async {
    final app = await AppHarness.pump(tester);
    await app.open('/welcome/shop');

    for (final key in [
      ShopKeys.address,
      ShopKeys.access,
      ShopKeys.parking,
      ShopKeys.mapPlaceholder,
      ShopKeys.director,
      ShopKeys.interior,
    ]) {
      expect(find.byKey(key), findsOneWidget);
    }
  });
}
