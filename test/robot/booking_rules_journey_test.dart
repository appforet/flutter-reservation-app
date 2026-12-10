// ロボットテスト（#112 テスト方針 5）: スタッフが営業時間・予約枠の画面で予約の決まりを
// 変える → お客さんの予約の流れ・予約詳細に、そのとおりに効く。
//
// - キャンセル受付期限（#124）: 「前日12時」にすると、お客さんの確認の画面の 1 行と
//   予約詳細の期限の案内がその時刻になり、前日の 12:00 を過ぎると「予約をキャンセル
//   する」が期限を過ぎた案内に替わる。
// - 当日予約の締切（#125）: 「開始1時間前」にすると、お客さんの日時選択に今日の列が
//   出て、締切の後の今日の予約枠を予約できる。
// - 予約枠の間隔（#126）: 「60分」にすると、お客さんの日時選択の時刻の行が
//   1 時間おきになり、その予約枠を予約できる。
//
// 偽物のリポジトリと固定の時計で、アプリ全体を `flutter test` で動かす。操作の対象は
// 文言の変更で壊れない Key で探す（store_settings_journey_test.dart と同じ形）。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_option_sheet.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/my_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_complete_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_detail_page.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';
import 'package:reservation_app/features/staff_home/presentation/staff_home_page.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_section.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_page.dart';

import '../support/app_harness.dart';

// 既定の今日は 2026-11-12（木）9:00。明日 11 月 13 日（金）10:00 を予約する。
// キャンセル受付期限を前日12時にすると、期限は 11 月 12 日 12:00。
const _date = JstDate(2026, 11, 13);
const _time = JstTime(10, 0);

void main() {
  testWidgets('スタッフがキャンセル受付期限を前日12時にすると、お客さんの案内とキャンセルのボタンがそのとおりになる', (
    tester,
  ) async {
    final app = await AppHarness.pump(tester);

    // スタッフとしてログインし、営業時間・予約枠の画面でキャンセル受付期限を前日12時にする。
    await app.openLogin();
    await app.tap(LoginPage.tryAsStaffKey);
    await app.tap(StaffHomeKeys.scheduleMenu);
    expect(app.location, AppRoutes.staffSchedule);
    expect(
      tester.widget<Text>(find.byKey(ScheduleKeys.cancelDeadlineValue)).data,
      '前日24時',
    );
    await app.tap(ScheduleKeys.cancelDeadline);
    await app.tap(ScheduleKeys.cancelDeadlineOption(12));
    expect(find.byKey(AppOptionSheetKeys.sheet), findsNothing);
    // 選んだだけでは保存しない。画面下部の「保存する」で保存する（#281 要件 1・2）。
    expect(app.storeSettings.bookingRules.value.customerCancelDeadlineHour, 24);
    await app.tap(BusinessHoursKeys.save);
    expect(app.storeSettings.bookingRules.value.customerCancelDeadlineHour, 12);

    // ログアウトして、お客さんとして試す。
    await app.tap(AppTabKeys.staffHome);
    await app.tap(StaffHomeKeys.logout);
    await app.tap(LogoutDialog.confirmKey);
    await app.openLogin();
    await app.tap(LoginPage.tryAsCustomerKey);

    // 明日 10:00 を選ぶと、確認の画面のカードの下に、前日 11:59 までと出る。
    await app.tap(AppTabKeys.customerReserve);
    await app.tap(MenuSelectionKeys.card('zenshin-60'));
    await app.tap(MenuSelectionKeys.next);
    await app.tap(WeekTableKeys.cell(_date, _time));
    await app.tap(DatetimeSelectionKeys.next);
    expect(app.location, AppRoutes.reserveConfirm);
    expect(
      tester
          .widget<Text>(find.byKey(ReservationConfirmKeys.cancelDeadline))
          .data,
      contains('前日 11:59'),
    );
    await app.tap(ReservationConfirmKeys.confirmButton);
    final reservationId = app.reservations.createdIds.single;

    // マイページから予約詳細を開くと、期限の案内は前日 11:59 までで、今（9:00）はまだ
    // キャンセルできる。
    await app.tap(ReservationCompleteKeys.backToHome);
    await app.tap(AppTabKeys.customerMypage);
    await app.tap(MyPageKeys.row(reservationId));
    expect(app.location, AppRoutes.reservationDetail(reservationId));
    expect(
      find.descendant(
        of: find.byKey(ReservationDetailKeys.deadlineNotice),
        matching: find.textContaining('前日 11:59', findRichText: true),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(ReservationDetailKeys.cancel(reservationId)),
      findsOneWidget,
    );

    // 開いたまま 12:00 になると、「予約をキャンセルする」が期限を過ぎた案内に替わる。
    app.clock.current = DateTime.parse('2026-11-12T12:00:00+09:00');
    await tester.pump(const Duration(hours: 3));
    await tester.pumpAndSettle();

    expect(
      find.byKey(ReservationDetailKeys.cancel(reservationId)),
      findsNothing,
    );
    expect(
      find.byKey(
        ReservationDetailKeys.cancelDeadlinePassedNotice(reservationId),
      ),
      findsOneWidget,
    );
  });

  testWidgets('スタッフが当日予約の締切を開始1時間前にすると、お客さんの日時選択で、締切の後の今日の予約枠を予約できる', (
    tester,
  ) async {
    // 今は 2026-11-12（木）9:00。開始1時間前なら、今日の 10:00 はちょうどなので
    // 予約できず、10:30 から予約できる。
    const today = JstDate(2026, 11, 12);
    final app = await AppHarness.pump(tester);

    // スタッフとして、営業時間・予約枠の画面で当日予約の締切を開始1時間前にする。
    await app.openLogin();
    await app.tap(LoginPage.tryAsStaffKey);
    await app.tap(StaffHomeKeys.scheduleMenu);
    await app.tap(ScheduleKeys.sameDayCutoff);
    await app.tap(ScheduleKeys.sameDayCutoffOption(1));
    await app.tap(BusinessHoursKeys.save);
    expect(app.storeSettings.bookingRules.value.sameDayCutoffHours, 1);

    await app.tap(AppTabKeys.staffHome);
    await app.tap(StaffHomeKeys.logout);
    await app.tap(LogoutDialog.confirmKey);
    await app.openLogin();
    await app.tap(LoginPage.tryAsCustomerKey);

    // 日時選択の表は今日の列から始まり（当日予約を受け付けないときと同じ）、案内は
    // アプリで受け付ける締切になる。
    await app.tap(AppTabKeys.customerReserve);
    await app.tap(MenuSelectionKeys.card('zenshin-60'));
    await app.tap(MenuSelectionKeys.next);
    expect(find.byKey(WeekTableKeys.header(today)), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(DatetimeSelectionKeys.sameDayNotice)).data,
      contains('1時間前'),
    );

    // 今日の 10:30 を予約できる。
    await app.tap(WeekTableKeys.cell(today, const JstTime(10, 30)));
    await app.tap(DatetimeSelectionKeys.next);
    await app.tap(ReservationConfirmKeys.confirmButton);
    expect(app.location, AppRoutes.reserveComplete);
    expect(
      app.reservations.created.values.single.startAt,
      today.at(const JstTime(10, 30)),
    );
    expect(
      BookingRules.defaults.copyWith(sameDayCutoffHours: 1),
      app.storeSettings.bookingRules.value,
    );
  });
  testWidgets('スタッフが予約枠の間隔を60分にすると、お客さんの日時選択の時刻の行が1時間おきになる', (
    tester,
  ) async {
    final app = await AppHarness.pump(tester);

    // スタッフとして、営業時間・予約枠の画面で予約枠の間隔を 60分にする。
    await app.openLogin();
    await app.tap(LoginPage.tryAsStaffKey);
    await app.tap(StaffHomeKeys.scheduleMenu);
    await app.tap(ScheduleKeys.slotIntervalOption(60));
    await app.tap(BusinessHoursKeys.save);
    expect(app.storeSettings.bookingRules.value.slotIntervalMinutes, 60);

    await app.tap(AppTabKeys.staffHome);
    await app.tap(StaffHomeKeys.logout);
    await app.tap(LogoutDialog.confirmKey);
    await app.openLogin();
    await app.tap(LoginPage.tryAsCustomerKey);

    // 明日の列は 10:00・11:00…と 1 時間おきに並び、10:30 の行はない。
    await app.tap(AppTabKeys.customerReserve);
    await app.tap(MenuSelectionKeys.card('zenshin-60'));
    await app.tap(MenuSelectionKeys.next);
    expect(find.byKey(WeekTableKeys.cell(_date, _time)), findsOneWidget);
    expect(
      find.byKey(WeekTableKeys.cell(_date, const JstTime(10, 30))),
      findsNothing,
    );
    expect(
      find.byKey(WeekTableKeys.cell(_date, const JstTime(11, 0))),
      findsOneWidget,
    );

    // 11:00 を予約できる。
    await app.tap(WeekTableKeys.cell(_date, const JstTime(11, 0)));
    await app.tap(DatetimeSelectionKeys.next);
    await app.tap(ReservationConfirmKeys.confirmButton);
    expect(app.location, AppRoutes.reserveComplete);
    expect(
      app.reservations.created.values.single.startAt,
      _date.at(const JstTime(11, 0)),
    );
  });
}
