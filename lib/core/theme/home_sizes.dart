import 'package:flutter/painting.dart';

/// ホームの寸法と文字の大きさ。デザイン案の inline style の値を名前付きの定数に
/// したもの（要件 5、技術的な決定 1）。画面に共通の部品の寸法は `AppSizes` にある。
///
/// デザイン案: docs/design/Home.dc.html
abstract final class HomeSizes {
  /// 上部の余白（`padding:52px 16px 8px` の左右と下。上は端末の上の余白に任せる）。
  static const EdgeInsets headerPadding = EdgeInsets.fromLTRB(16, 8, 16, 8);

  /// 上部のお店の印の大きさ（`svg width="36"`）。
  static const double brandMarkSize = 36;

  /// 上部のお店の印と店名の間隔（`gap:10px`）。
  static const double brandGap = 10;

  /// 上部の店名の文字（`font-size:18px`）。
  static const double brandNameFontSize = 18;

  /// 本文の余白（`padding:8px 16px 32px`）。
  static const EdgeInsets bodyPadding = EdgeInsets.fromLTRB(16, 8, 16, 32);

  /// 本文のまとまりの間隔（`gap:24px`）。
  static const double sectionGap = 24;

  /// 本文の左右の余白（メニューのカードの横の並びを画面の端まで出すのに使う）。
  static const double bodyHorizontalPadding = 16;

  /// あいさつとお名前の間隔（`gap:4px`）。
  static const double greetingGap = 4;

  /// あいさつの文字（`font-size:14px`）。
  static const double greetingFontSize = 14;

  /// お名前の文字（`font-size:22px`）。
  static const double customerNameFontSize = 22;

  /// 次回のご予約・「予約する」のカードの余白（`padding:18px`）。
  static const EdgeInsets featureCardPadding = EdgeInsets.all(18);

  /// 次回のご予約・「予約する」のカードの角丸（`border-radius:20px`）。
  static const double featureCardRadius = 20;

  /// 次回のご予約のカードの中の間隔（`gap:12px`）。
  static const double nextReservationGap = 12;

  /// 次回のご予約の見出しの文字（`font-size:13px`）。
  static const double nextReservationHeadingFontSize = 13;

  /// 次回のご予約の見出しの濃さ（`opacity:0.95`）。
  static const double nextReservationHeadingOpacity = 0.95;

  /// 次回のご予約の「予約確定」の札の余白（`padding:3px 10px`）。
  static const EdgeInsets nextReservationBadgePadding = EdgeInsets.symmetric(
    horizontal: 10,
    vertical: 3,
  );

  /// 次回のご予約の「予約確定」の札の角丸（`border-radius:10px`）。
  static const double nextReservationBadgeRadius = 10;

  /// 次回のご予約の日時とメニューの間隔（`gap:4px`）。
  static const double nextReservationLineGap = 4;

  /// 次回のご予約の日時の文字（`font-size:24px`）。
  static const double nextReservationWhenFontSize = 24;

  /// 次回のご予約のメニューの文字（`font-size:14px`）。
  static const double nextReservationMenuFontSize = 14;

  /// 「予約内容を確認」の角丸（`border-radius:12px`）。
  static const double viewReservationRadius = 12;

  /// 「予約内容を確認」の地の白の濃さ（`rgba(255,255,255,0.16)`）。
  static const double viewReservationFillOpacity = 0.16;

  /// 「予約内容を確認」の文字（`font-size:14px`）。
  static const double viewReservationFontSize = 14;

  /// 「予約内容を確認」の矢印の大きさ（`svg width="16"`）と、文字との間隔（`gap:4px`）。
  static const double viewReservationIconSize = 16;
  static const double viewReservationIconGap = 4;

  /// 「予約する」のカードの枠線の太さ（`border:1.5px`）。
  static const double reserveCardBorderWidth = 1.5;

  /// 「予約する」のカードの中の間隔（`gap:16px`）。
  static const double reserveCardGap = 16;

  /// 「予約する」のカードのアイコンの地の大きさ（`52px`）と角丸（`16px`）。
  static const double reserveIconBoxSize = 52;
  static const double reserveIconBoxRadius = 16;

  /// 「予約する」のカードのアイコンの大きさ（`svg width="28"`）。
  static const double reserveIconSize = 28;

  /// 「予約する」の題名と説明の間隔（`gap:2px`）。
  static const double reserveTextGap = 2;

  /// 「予約する」の題名の文字（`font-size:18px`）。
  static const double reserveTitleFontSize = 18;

  /// 「予約する」の説明の文字（`font-size:13px`）。
  static const double reserveSubtitleFontSize = 13;

  /// 「予約する」の矢印の大きさ（`svg width="22"`）。
  static const double reserveChevronSize = 22;

  /// 見出しと中身の間隔（`section` の `gap:12px`）。
  static const double sectionContentGap = 12;

  /// 今日の空き時間の時刻の札の間隔（`gap:8px`）。
  static const double slotGap = 8;

  /// 今日の空き時間の時刻の札の最小の幅（`min-width:64px`）。
  static const double slotMinWidth = 64;

  /// 今日の空き時間の時刻の札の余白（`padding:10px 0`）。左右は、時刻が札の幅に
  /// 収まらないとき（文字を大きくしたとき）にだけ効くよう、少しだけ取る。
  static const EdgeInsets slotPadding = EdgeInsets.symmetric(
    horizontal: 8,
    vertical: 10,
  );

  /// 今日の空き時間の時刻の札の角丸（`border-radius:12px`）。
  static const double slotRadius = 12;

  /// 今日の空き時間の時刻と印の間隔（`gap:2px`）。
  static const double slotLineGap = 2;

  /// 今日の空き時間の時刻の文字（`font-size:15px`）。
  static const double slotTimeFontSize = 15;

  /// 今日の空き時間の印の文字（`font-size:16px;line-height:1`）。
  static const double slotMarkFontSize = 16;
  static const double slotMarkLineHeight = 1;

  /// 今日の空き時間の下の、当日の予約の一言の文字と、札との間隔（デザイン案にない。
  /// 「予約する」の説明（13px sub）より控えめにする）。
  static const double slotNoteFontSize = 12;
  static const double slotNoteGap = 8;

  /// 空き時間・次回のご予約がないときの文字（`font-size:14px`、デザイン案にない状態）。
  static const double emptyFontSize = 14;

  /// メニューのカードの間隔（`gap:12px`）。
  static const double menuCardGap = 12;

  /// メニューのカードの幅（`width:168px`）。
  static const double menuCardWidth = 168;

  /// メニューのカードの画像の枠の高さ（`height:112px`）と角丸（`14px`）。
  static const double menuImageHeight = 112;
  static const double menuImageRadius = 14;

  /// メニューのカードの中の間隔（`gap:8px`）。
  static const double menuCardInnerGap = 8;

  /// メニューの名前の文字（`font-size:14px;line-height:1.4`）。
  static const double menuNameFontSize = 14;
  static const double menuNameLineHeight = 1.4;

  /// メニューの所要時間と料金の文字（`font-size:12px`）。
  static const double menuSummaryFontSize = 12;

  /// お店の情報のカードの余白（`padding:14px`）と角丸（`16px`）。
  static const EdgeInsets shopCardPadding = EdgeInsets.all(14);
  static const double shopCardRadius = 16;

  /// お店の情報のカードの中の間隔（`gap:14px`）。
  static const double shopCardGap = 14;

  /// お店の情報のカードの題名と営業時間の間隔（`gap:4px`）。
  static const double shopCardTextGap = 4;

  /// お店の情報のカードの題名の文字（`font-size:15px`）。
  static const double shopCardTitleFontSize = 15;

  /// お店の情報のカードの営業時間の文字（`font-size:12px;line-height:1.6`）。
  static const double shopCardDetailFontSize = 12;
  static const double shopCardDetailLineHeight = 1.6;

  /// お店の情報のカードの矢印の大きさ（`svg width="20"`）。
  static const double shopCardChevronSize = 20;
}
