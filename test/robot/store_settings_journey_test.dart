// ロボットテスト 2（テスト方針 5）: スタッフが営業時間・予約枠の画面で休業日を追加 → お客さんの日時選択の
// 週の表で、その日の列がすべて「休」になる。あわせて、営業時間の保存も同じように
// お客さんの週の表に届くことと、どちらもお客さんのホームに出ることを確かめる。
//
// 偽物のリポジトリと固定の時計で、アプリ全体を `flutter test` で動かす。操作の対象は
// 文言の変更で壊れない Key で探す。スタッフの操作で偽物のリポジトリに書いた休業日が、
// お客さんの日時選択に反映されることを確かめる。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/home/presentation/shop_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_section.dart';
import 'package:reservation_app/features/store_settings/presentation/closed_days_section.dart';
import 'package:reservation_app/features/store_settings/presentation/settings_page.dart';

import '../support/app_harness.dart';

// 既定の今日は 2026-11-12（木）。最初の週は 13 日（金）〜19 日（木）。
// 11 月 18 日（水）は営業日（10:00〜19:00）で、休業日にする日。
const _closedDay = JstDate(2026, 11, 18);
const _otherOpenDay = JstDate(2026, 11, 17);

/// [date] の列の、行の時刻ごとの印。
List<String> _columnMarks(WidgetTester tester, JstDate date) {
  final cells = find.byWidgetPredicate(
    (widget) =>
        widget.key is ValueKey<String> &&
        (widget.key! as ValueKey<String>).value.startsWith(
          'slotCell:${date.toIsoString()}T',
        ),
  );
  return [
    for (final cell in cells.evaluate())
      tester
          .widgetList<Text>(
            find.descendant(
              of: find.byWidget(cell.widget),
              matching: find.byType(Text),
            ),
          )
          .single
          .data!,
  ];
}

void main() {
  testWidgets('スタッフが休業日を追加すると、お客さんの週の表で、その日の列がすべて「休」になる', (
    tester,
  ) async {
    final app = await AppHarness.pump(tester);

    // スタッフとしてログインし、営業時間・予約枠の画面の臨時休業の欄で 11 月 18 日を追加する。
    await app.openLogin();
    await app.tap(LoginPage.tryAsStaffKey);
    expect(app.location, AppRoutes.staffReservations);
    await app.tap(AppTabKeys.staffSettings);
    await app.tap(SettingsKeys.schedule);
    expect(app.location, AppRoutes.staffSchedule);
    await app.tap(ClosedDaysKeys.add);
    await tester.tap(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.text('${_closedDay.day}'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byKey(ClosedDaysKeys.row(_closedDay)), findsOneWidget);

    // ログアウトして、お客さんとして試す（ログアウトは設定の項目一覧の右上のメニューから）。
    await app.tap(AppTabKeys.staffSettings);
    await app.tap(AccountMenuButton.buttonKey);
    await app.tap(AccountMenuButton.logoutItemKey);
    // ログアウトの確認は、スタッフにも出る（#87 要件 32、L17）。
    await app.tap(LogoutDialog.confirmKey);
    expect(app.location, AppRoutes.welcome);
    await app.openLogin();
    await app.tap(LoginPage.tryAsCustomerKey);

    // ホームのお店の情報から開くお店の画面の、臨時休業の行にも出る。
    expect(app.location, AppRoutes.home);
    await tester.ensureVisible(find.byKey(HomeKeys.shopInfo));
    await app.tap(HomeKeys.shopInfo);
    expect(app.location, AppRoutes.shop);
    expect(
      tester.widget<Text>(find.byKey(ShopKeys.temporaryClosures)).data,
      contains('11月18日（水）'),
    );

    // メニューを選んで、日時選択の週の表を開く。
    await app.tap(AppTabKeys.customerReserve);
    await app.tap(MenuSelectionKeys.card('zenshin-60'));
    await app.tap(MenuSelectionKeys.next);
    expect(app.location, AppRoutes.reserveDatetime);
    expect(find.byKey(WeekTableKeys.header(_closedDay)), findsOneWidget);

    final closedMarks = _columnMarks(tester, _closedDay);
    expect(closedMarks, isNotEmpty);
    expect(closedMarks.every((mark) => mark == '休'), isTrue);
    // ほかの営業日は、休業日にしていないので ◎ が残る。
    expect(_columnMarks(tester, _otherOpenDay), contains('◎'));
  });

  testWidgets('スタッフが水曜を定休日にして保存すると、お客さんの週の表で水曜の列がすべて「休」になる', (
    tester,
  ) async {
    final app = await AppHarness.pump(tester);

    await app.openLogin();
    await app.tap(LoginPage.tryAsStaffKey);
    await app.open(AppRoutes.staffSchedule);
    await app.tap(BusinessHoursKeys.openSwitch(DateTime.wednesday));
    await app.tap(BusinessHoursKeys.save);
    expect(
      find.byKey(BusinessHoursKeys.regularHoliday(DateTime.wednesday)),
      findsOneWidget,
    );

    await app.tap(AppTabKeys.staffSettings);
    await app.tap(AccountMenuButton.buttonKey);
    await app.tap(AccountMenuButton.logoutItemKey);
    // ログアウトの確認は、スタッフにも出る（#87 要件 32、L17）。
    await app.tap(LogoutDialog.confirmKey);
    await app.openLogin();
    await app.tap(LoginPage.tryAsCustomerKey);

    // ホームのお店の情報の定休日にも水曜が出る。
    final hours = find.byKey(HomeKeys.hoursSummary);
    await tester.ensureVisible(hours);
    expect(tester.widget<Text>(hours).data, contains('水曜日'));

    await app.tap(AppTabKeys.customerReserve);
    await app.tap(MenuSelectionKeys.card('zenshin-60'));
    await app.tap(MenuSelectionKeys.next);

    final wednesdayMarks = _columnMarks(tester, _closedDay);
    expect(wednesdayMarks, isNotEmpty);
    expect(wednesdayMarks.every((mark) => mark == '休'), isTrue);
    expect(_columnMarks(tester, _otherOpenDay), contains('◎'));
  });
}
