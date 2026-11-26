// ロボットテスト 1（テスト方針 5）: お客さんがログイン → ホーム → 下のタブの「予約する」→
// メニュー選択（カード →「日時を選ぶ」）→ 週の表の ◎ →「確認画面へ」→ 内容の確認 →
// 予約 → 完了の「ホームに戻る」→ マイページ → 予約詳細で確認 → キャンセル。
// もう 1 つは、ホーム → メニューのカード → 日時選択 → 戻る（要件 66、#33 要件 11）。
//
// 偽物のリポジトリと固定の時計で、アプリ全体を `flutter test` で動かす。操作の対象は
// 文言の変更で壊れない Key で探す。予約を作ると偽物の占有の記録が埋まり、キャンセルすると
// 空くので、キャンセルのあとに週の表のその枠が ○ に戻ることも確かめる（要件 40）。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/cancel_reservation_dialog.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/my_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_complete_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_detail_page.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';

import '../support/app_harness.dart';

// 既定の今日は 2026-11-12（木）9:00。最初の週は 13 日（金）〜19 日（木）。
// 11 月 13 日（金）10:00 の全身整体（60 分）を予約する。
const _date = JstDate(2026, 11, 13);
const _time = JstTime(10, 0);

/// 週の表の [date] の [time] のます目の印（「◎」「×」「休」「−」）。
String _markAt(WidgetTester tester, JstDate date, JstTime time) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(WeekTableKeys.cell(date, time)),
        matching: find.byType(Text),
      ),
    )
    .data!;

Finder _textIn(Key key, String text) =>
    find.descendant(of: find.byKey(key), matching: find.text(text));

void main() {
  testWidgets('お客さんがログインして予約し、マイページから予約詳細を開いてキャンセルすると、その枠が空き枠に戻る', (
    tester,
  ) async {
    final app = await AppHarness.pump(tester);

    // お客さんとして試すと、ホームが開く。
    await app.openLogin();
    await app.tap(LoginPage.tryAsCustomerKey);
    expect(app.location, AppRoutes.home);

    // 下のタブの「予約する」から、メニュー選択 → 日時選択の週の表へ。
    await app.tap(AppTabKeys.customerReserve);
    expect(app.location, AppRoutes.reserve);
    await app.tap(MenuSelectionKeys.card('zenshin-60'));
    expect(app.location, AppRoutes.reserve, reason: 'カードを押すと選ぶだけ');
    await app.tap(MenuSelectionKeys.next);
    expect(app.location, AppRoutes.reserveDatetime);
    expect(_markAt(tester, _date, _time), '◎');

    // ◎ を押して選び、「確認画面へ」で内容の確認へ進み、予約を確定する。
    await app.tap(WeekTableKeys.cell(_date, _time));
    expect(app.location, AppRoutes.reserveDatetime);
    await app.tap(DatetimeSelectionKeys.next);
    expect(app.location, AppRoutes.reserveConfirm);
    await app.tap(ReservationConfirmKeys.confirmButton);
    expect(app.location, AppRoutes.reserveComplete);
    expect(app.reservations.createCalls, 1);
    final reservationId = app.reservations.createdIds.single;
    // 予約で、10:00 と 10:30 の 2 件の占有の記録が埋まる。
    expect(app.availability.occupied.value, hasLength(2));

    // 完了画面の「ホームに戻る」でホームへ。下のタブの「マイページ」で、「ご予約中」に今の予約が出る。
    await app.tap(ReservationCompleteKeys.backToHome);
    expect(app.location, AppRoutes.home);
    await app.tap(AppTabKeys.customerMypage);
    expect(app.location, AppRoutes.mypage);
    final row = MyPageKeys.row(reservationId);
    expect(_textIn(row, '10:00〜11:00'), findsOneWidget);
    expect(_textIn(row, '全身整体（60分）'), findsOneWidget);

    // 行を押すと予約詳細が開き、日時・料金と「予約確定」が出る。
    await app.tap(row);
    expect(app.location, AppRoutes.reservationDetail(reservationId));
    expect(find.text('11月13日（金）'), findsOneWidget);
    expect(find.text('10:00 〜 11:00'), findsOneWidget);
    expect(find.text('¥6,000（税込）・お支払いは店頭にて'), findsOneWidget);
    expect(
      _textIn(ReservationDetailKeys.status(reservationId), '予約確定'),
      findsOneWidget,
    );

    // 「予約をキャンセルする」→ 確認の「キャンセルする」で、元の画面のまま「キャンセルしました」。
    await app.tap(ReservationDetailKeys.cancel(reservationId));
    expect(find.byType(CancelReservationDialog), findsOneWidget);
    await app.tap(CancelReservationDialog.confirmKey);

    expect(app.location, AppRoutes.reservationDetail(reservationId));
    expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    expect(find.text('キャンセルしました'), findsOneWidget);
    expect(
      app.reservations.cancelCalls.single,
      (reservationId: reservationId, cancelledBy: CancelledBy.customer),
    );
    expect(
      _textIn(ReservationDetailKeys.status(reservationId), 'キャンセル'),
      findsOneWidget,
    );
    expect(
      find.byKey(ReservationDetailKeys.cancel(reservationId)),
      findsNothing,
    );

    // マイページに戻ると、その予約は予約履歴に「キャンセル」で出る。
    await app.tap(AppTopBarKeys.back);
    expect(app.location, AppRoutes.mypage);
    expect(
      _textIn(MyPageKeys.status(reservationId), 'キャンセル'),
      findsOneWidget,
    );

    // キャンセルで、占有の記録が消える。
    expect(app.availability.occupied.value, isEmpty);

    // 「予約する」タブからもう一度同じメニューの週の表を開くと、その枠は ○ に戻っている。
    await app.tap(AppTabKeys.customerReserve);
    await app.tap(MenuSelectionKeys.card('zenshin-60'));
    await app.tap(MenuSelectionKeys.next);
    expect(_markAt(tester, _date, _time), '◎');
  });

  testWidgets('お客さんがホームのメニューのカードから日時選択に進み、「戻る」でメニュー選択に戻る', (
    tester,
  ) async {
    final app = await AppHarness.pump(tester);
    await app.openLogin();
    await app.tap(LoginPage.tryAsCustomerKey);
    expect(app.location, AppRoutes.home);

    // カードを押すと、メニュー選択を出さずに、そのメニューの週の表が開く。
    await app.tap(HomeKeys.menuCard('kata-kubi-30'));
    expect(app.location, AppRoutes.reserveDatetime);
    expect(find.text('肩・首集中ケア（30分）'), findsOneWidget);
    expect(_markAt(tester, _date, _time), '◎');

    // 「戻る」でメニュー選択に戻り、日時選択にまた進まない。
    await app.tap(AppTopBarKeys.back);
    expect(app.router.state.uri.toString(), AppRoutes.reserve);
    expect(find.byKey(MenuSelectionKeys.card('kata-kubi-30')), findsOneWidget);

    // メニュー選択から、別のメニューで先へ進める。
    await app.tap(MenuSelectionKeys.card('zenshin-60'));
    await app.tap(MenuSelectionKeys.next);
    expect(app.location, AppRoutes.reserveDatetime);
    expect(find.text('全身整体（60分）'), findsOneWidget);
  });
}
