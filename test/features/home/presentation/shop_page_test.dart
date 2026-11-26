import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_tab_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/home/presentation/shop_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fake_store_settings_repository.dart';

const _customer = AuthUser(uid: 'c1', isAnonymous: true, displayName: 'ゲスト');

// 既定の今日は 2026-11-12（木）。30 日後は 12 月 12 日（土）。
const _nov25 = JstDate(2026, 11, 25);
const _dec13 = JstDate(2026, 12, 13);

/// お客さんとしてログインし、お店の画面（`/shop`）を開く。
Future<AppHarness> _openShop(
  WidgetTester tester, {
  FakeStoreSettingsRepository? storeSettings,
  bool settle = true,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _customer),
    storeSettings: storeSettings,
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

    testWidgets('電話番号は ARB の店舗の電話番号', (tester) async {
      await _openShop(tester);

      expect(_text(tester, ShopKeys.phoneNumber), '00-0000-0000');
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

  testWidgets('文字の大きさ 2.0 でも、はみ出さず、いちばん下（電話番号）までスクロールして見られる', (tester) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _customer),
      textScale: 2,
    );
    await app.open('/shop');

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(ShopKeys.phoneNumber));
    await tester.pumpAndSettle();
    final phone = tester.getRect(find.byKey(ShopKeys.phoneNumber));
    expect(
      phone.bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(AppTabBar)).top),
    );
  });
}
