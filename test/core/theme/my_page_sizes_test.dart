import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/my_page_sizes.dart';

/// マイページと予約詳細の寸法が、デザイン案の inline style の値と同じか
/// （テスト方針 4）。
///
/// デザイン案: docs/design/MyPage.dc.html・docs/design/ReservationDetail.dc.html
void main() {
  test('マイページの寸法が、デザイン案（MyPage）の値と同じ', () {
    // 本文 `padding:8px 16px 32px;gap:24px`、見出しと中身 `gap:12px`
    expect(MyPageSizes.bodyPadding, const EdgeInsets.fromLTRB(16, 8, 16, 32));
    expect(MyPageSizes.sectionGap, 24);
    expect(MyPageSizes.sectionContentGap, 12);
    // お名前のカード `padding:18px;gap:16px`、丸 64、アイコン 32、お名前 20px
    expect(MyPageSizes.profilePadding, const EdgeInsets.all(18));
    expect(MyPageSizes.profileGap, 16);
    expect(MyPageSizes.avatarSize, 64);
    expect(MyPageSizes.avatarIconSize, 32);
    expect(MyPageSizes.profileNameFontSize, 20);
    // お名前の下の行 `gap:4px`、会員番号・来店の回数 13px
    expect(MyPageSizes.profileLineGap, 4);
    expect(MyPageSizes.profileMetaFontSize, 13);
    // 「ご予約中」 `gap:14px`、日付の札 58×62・角丸 12、11px / 22px・line-height 1.1
    expect(MyPageSizes.upcomingGap, 14);
    expect(MyPageSizes.dateTileWidth, 58);
    expect(MyPageSizes.dateTileHeight, 62);
    expect(MyPageSizes.dateTileRadius, 12);
    expect(MyPageSizes.dateTileCaptionFontSize, 11);
    expect(MyPageSizes.dateTileDayFontSize, 22);
    expect(MyPageSizes.dateTileDayHeight, 1.1);
    expect(MyPageSizes.upcomingTimeFontSize, 16);
    expect(MyPageSizes.upcomingMenuFontSize, 13);
    expect(MyPageSizes.upcomingLineGap, 4);
    expect(MyPageSizes.upcomingChevronSize, 20);
    // 予約履歴の行 `padding:14px 16px;gap:12px`、13px / 15px、区切り 1px・字下げ 16
    expect(
      MyPageSizes.historyRowPadding,
      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );
    expect(MyPageSizes.historyRowGap, 12);
    expect(MyPageSizes.historyLineGap, 4);
    expect(MyPageSizes.historyWhenFontSize, 13);
    expect(MyPageSizes.historyMenuFontSize, 15);
    expect(MyPageSizes.rowDividerThickness, 1);
    expect(MyPageSizes.rowDividerIndent, 16);
    // ログアウトの行 `min-height:56px;padding:0 16px;gap:14px`、アイコン 22、15px
    expect(MyPageSizes.actionRowHeight, 56);
    expect(MyPageSizes.actionRowHorizontalPadding, 16);
    expect(MyPageSizes.actionRowGap, 14);
    expect(MyPageSizes.actionRowIconSize, 22);
    expect(MyPageSizes.actionRowFontSize, 15);
  });

  test('予約詳細の寸法が、デザイン案（ReservationDetail）の値と同じ', () {
    // 日時のカード `padding:22px 16px;gap:10px;border-radius:20px`、24px / 20px
    expect(
      ReservationDetailSizes.heroPadding,
      const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
    );
    expect(ReservationDetailSizes.heroGap, 10);
    expect(ReservationDetailSizes.heroRadius, 20);
    expect(ReservationDetailSizes.heroDateFontSize, 24);
    expect(ReservationDetailSizes.heroTimeFontSize, 20);
    // 内容のカード `padding:4px 16px`、行 `padding:12px 0;gap:12px`、
    // 名前と中身 `gap:2px`、アイコン 20、12px / 15px・line-height 1.6
    expect(
      ReservationDetailSizes.infoPadding,
      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    );
    expect(
      ReservationDetailSizes.infoRowPadding,
      const EdgeInsets.symmetric(vertical: 12),
    );
    expect(ReservationDetailSizes.infoRowGap, 12);
    expect(ReservationDetailSizes.infoLineGap, 2);
    expect(ReservationDetailSizes.infoIconSize, 20);
    expect(ReservationDetailSizes.infoLabelFontSize, 12);
    expect(ReservationDetailSizes.infoValueFontSize, 15);
    expect(ReservationDetailSizes.infoValueHeight, 1.6);
    // 期限の案内 `padding:14px;gap:10px;border-radius:12px`、アイコン 20、
    // 13px・line-height 1.7
    expect(ReservationDetailSizes.noticePadding, const EdgeInsets.all(14));
    expect(ReservationDetailSizes.noticeGap, 10);
    expect(ReservationDetailSizes.noticeRadius, 12);
    expect(ReservationDetailSizes.noticeIconSize, 20);
    expect(ReservationDetailSizes.noticeFontSize, 13);
    expect(ReservationDetailSizes.noticeHeight, 1.7);
    // 「予約をキャンセルする」 `min-height:48px`、15px 700、ボタンの並び `gap:10px`
    expect(ReservationDetailSizes.cancelButtonHeight, 48);
    expect(ReservationDetailSizes.cancelButtonFontSize, 15);
    expect(ReservationDetailSizes.actionsGap, 10);
  });
}
