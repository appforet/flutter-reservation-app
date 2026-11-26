import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/staff_reservations_sizes.dart';

/// スタッフの予約一覧の寸法が、デザイン案の inline style の値と同じか
/// （テスト方針 4）。
///
/// デザイン案: docs/design/AdminReservations.dc.html
void main() {
  test('スタッフの予約一覧の寸法が、デザイン案（AdminReservations）の値と同じ', () {
    // 本文 `padding:8px 16px 32px;gap:16px`
    expect(
      StaffReservationsSizes.bodyPadding,
      const EdgeInsets.fromLTRB(16, 8, 16, 32),
    );
    expect(StaffReservationsSizes.sectionGap, 16);
    // 年月 16px、「週表示」の場所のリンク 13px・アイコン 18・`gap:6px`
    expect(StaffReservationsSizes.monthFontSize, 16);
    expect(StaffReservationsSizes.monthLinkFontSize, 13);
    expect(StaffReservationsSizes.monthLinkIconSize, 18);
    expect(StaffReservationsSizes.monthLinkGap, 6);
    // 日付の札 `width:48px;height:64px;border-radius:14px;gap:2px`、並び `gap:8px`、
    // 曜日 11px・日 18px・件数 10px
    expect(StaffReservationsSizes.dayMaxWidth, 48);
    expect(StaffReservationsSizes.dayHeight, 64);
    expect(StaffReservationsSizes.dayRadius, 14);
    expect(StaffReservationsSizes.dayLineGap, 2);
    expect(StaffReservationsSizes.dayGap, 8);
    expect(StaffReservationsSizes.dayWeekdayFontSize, 11);
    expect(StaffReservationsSizes.dayNumberFontSize, 18);
    expect(StaffReservationsSizes.dayCountFontSize, 10);
    // 絞り込みの札 `min-height:40px;padding:0 14px;border-radius:20px`、
    // `font-size:13px`、並び `gap:8px`
    expect(StaffReservationsSizes.filterHeight, 40);
    expect(StaffReservationsSizes.filterHorizontalPadding, 14);
    expect(StaffReservationsSizes.filterRadius, 20);
    expect(StaffReservationsSizes.filterFontSize, 13);
    expect(StaffReservationsSizes.filterGap, 8);
    // 件数と空きの枠数 `gap:8px;padding:10px 14px;border-radius:12px;font-size:13px`、
    // アイコン 18
    expect(
      StaffReservationsSizes.summaryPadding,
      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    );
    expect(StaffReservationsSizes.summaryRadius, 12);
    expect(StaffReservationsSizes.summaryGap, 8);
    expect(StaffReservationsSizes.summaryIconSize, 18);
    expect(StaffReservationsSizes.summaryFontSize, 13);
    // 予約の行 `gap:14px;padding:14px 16px`、区切り `margin-left:16px`
    expect(
      StaffReservationsSizes.rowPadding,
      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );
    expect(StaffReservationsSizes.rowGap, 14);
    expect(StaffReservationsSizes.rowDividerIndent, 16);
    // 時刻 `width:48px`、16px / 11px、縦の線 `width:3px;border-radius:2px`
    expect(StaffReservationsSizes.timeColumnWidth, 48);
    expect(StaffReservationsSizes.startTimeFontSize, 16);
    expect(StaffReservationsSizes.endTimeFontSize, 11);
    expect(StaffReservationsSizes.barWidth, 3);
    expect(StaffReservationsSizes.barRadius, 2);
    // お名前 15px・メニュー 12px・`gap:4px`
    expect(StaffReservationsSizes.customerNameFontSize, 15);
    expect(StaffReservationsSizes.menuFontSize, 12);
    expect(StaffReservationsSizes.textGap, 4);
    // 「キャンセル」は電話のボタンの角丸 12 と、状態の札の文字 12px
    expect(StaffReservationsSizes.cancelRadius, 12);
    expect(StaffReservationsSizes.cancelFontSize, 12);
  });
}
