import 'package:flutter/painting.dart';

/// マイページと予約詳細の寸法と文字の大きさ。デザイン案の inline style の値を
/// 名前付きの定数にしたもの（要件 5、技術的な決定 1）。
///
/// 画面に共通の部品の寸法は `AppSizes` にある。ここには、この 2 つの画面にだけ出る
/// 部品の値を置く。高さは最小の値として使う。
///
/// デザイン案: docs/design/MyPage.dc.html・docs/design/ReservationDetail.dc.html
abstract final class MyPageSizes {
  // 本文（`padding:8px 16px 32px;gap:24px`）

  /// 本文の余白（下は、MediaQuery の下の余白（下のタブの中では 0）を足して使う）。
  static const EdgeInsets bodyPadding = EdgeInsets.fromLTRB(16, 8, 16, 32);

  /// 本文のセクションの間隔。
  static const double sectionGap = 24;

  /// セクションの見出しと中身の間隔（`gap:12px`）。
  static const double sectionContentGap = 12;

  // お名前のカード（`padding:18px;gap:16px`、丸は 64×64、アイコン 32、
  // お名前 `font-size:20px` Zen Maru Gothic 700）

  /// お名前のカードの余白。
  static const EdgeInsets profilePadding = EdgeInsets.all(18);

  /// お名前のカードの、丸とお名前の間隔。
  static const double profileGap = 16;

  /// お名前のカードの丸の大きさ。
  static const double avatarSize = 64;

  /// お名前のカードの丸の中のアイコンの大きさ。
  static const double avatarIconSize = 32;

  /// お名前の文字の大きさ。
  static const double profileNameFontSize = 20;

  /// お名前と、その下の会員番号・来店の回数の行の間隔（`gap:4px`）。
  static const double profileLineGap = 4;

  /// 会員番号・来店の回数の行の文字の大きさ（`font-size:13px`、sub の色）。
  static const double profileMetaFontSize = 13;

  // 「ご予約中」のカード（`padding:16px;gap:14px`、日付の札は 58×62・角丸 12）
  // 余白の 16 は、カード（`AppCard`）の既定の余白と同じ。

  /// 「ご予約中」のカードの、日付の札と中身の間隔。
  static const double upcomingGap = 14;

  /// 日付の札の幅。
  static const double dateTileWidth = 58;

  /// 日付の札の最小の高さ。
  static const double dateTileHeight = 62;

  /// 日付の札の角丸。
  static const double dateTileRadius = 12;

  /// 日付の札の月と曜日の文字の大きさ。
  static const double dateTileCaptionFontSize = 11;

  /// 日付の札の日の文字の大きさ（700）。
  static const double dateTileDayFontSize = 22;

  /// 日付の札の日の行の高さ（`line-height:1.1`）。
  static const double dateTileDayHeight = 1.1;

  /// 「ご予約中」のカードの時刻の文字の大きさ（700）。
  static const double upcomingTimeFontSize = 16;

  /// 「ご予約中」のカードのメニューの文字の大きさ。
  static const double upcomingMenuFontSize = 13;

  /// 「ご予約中」のカードの、時刻とメニューの間隔（`gap:4px`）。
  static const double upcomingLineGap = 4;

  /// 「ご予約中」のカードの右の矢印の大きさ。
  static const double upcomingChevronSize = 20;

  // 予約履歴の行（`padding:14px 16px;gap:12px`、日時 13px、メニュー 15px）

  /// 予約履歴の行の余白。
  static const EdgeInsets historyRowPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 14,
  );

  /// 予約履歴の行の、中身と状態のバッジの間隔。
  static const double historyRowGap = 12;

  /// 予約履歴の行の、日時とメニューの間隔（`gap:4px`）。
  static const double historyLineGap = 4;

  /// 予約履歴の行の日時の文字の大きさ。
  static const double historyWhenFontSize = 13;

  /// 予約履歴の行のメニューの文字の大きさ。
  static const double historyMenuFontSize = 15;

  /// 一覧のカードの行の区切りの線の太さ（`height:1px`）。
  static const double rowDividerThickness = 1;

  /// 一覧のカードの行の区切りの線の、左の字下げ（`margin-left:16px`）。
  static const double rowDividerIndent = 16;

  // 「プロフィール編集」とログアウトの行（`min-height:56px;padding:0 16px;gap:14px`、
  // アイコン 22、15px、右の矢印 18）

  /// 行の最小の高さ。
  static const double actionRowHeight = 56;

  /// 行の左右の余白。
  static const double actionRowHorizontalPadding = 16;

  /// 行の、アイコンと文字の間隔。
  static const double actionRowGap = 14;

  /// 行のアイコンの大きさ。
  static const double actionRowIconSize = 22;

  /// 行の文字の大きさ。
  static const double actionRowFontSize = 15;

  /// 「プロフィール編集」の行の右の矢印の大きさ。
  static const double actionRowChevronSize = 18;
}

/// 予約詳細の寸法と文字の大きさ（デザイン案: docs/design/ReservationDetail.dc.html）。
abstract final class ReservationDetailSizes {
  // 日時のカード（`padding:22px 16px;gap:10px;border-radius:20px;background:soft`、
  // 日付 24px Zen Maru Gothic 700、時刻 20px 700）

  /// 日時のカードの余白。
  static const EdgeInsets heroPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 22,
  );

  /// 日時のカードの中の間隔。
  static const double heroGap = 10;

  /// 日時のカードの角丸。
  static const double heroRadius = 20;

  /// 日時のカードの日付の文字の大きさ。
  static const double heroDateFontSize = 24;

  /// 日時のカードの時刻の文字の大きさ（700）。
  static const double heroTimeFontSize = 20;

  // 内容のカード（`padding:4px 16px`、行は `padding:12px 0;gap:12px`、
  // アイコン 20、名前 12px、中身 15px・行の高さ 1.6）

  /// 内容のカードの余白。
  static const EdgeInsets infoPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 4,
  );

  /// 内容のカードの行の上下の余白。
  static const EdgeInsets infoRowPadding = EdgeInsets.symmetric(vertical: 12);

  /// 内容のカードの行の、アイコンと中身の間隔。
  static const double infoRowGap = 12;

  /// 内容のカードの行の、名前と中身の間隔（`gap:2px`）。
  static const double infoLineGap = 2;

  /// 内容のカードの行のアイコンの大きさ。
  static const double infoIconSize = 20;

  /// 内容のカードの行の名前の文字の大きさ。
  static const double infoLabelFontSize = 12;

  /// 内容のカードの行の中身の文字の大きさ。
  static const double infoValueFontSize = 15;

  /// 内容のカードの行の中身の行の高さ。
  static const double infoValueHeight = 1.6;

  // 期限の案内（`padding:14px;gap:10px;border-radius:12px;background:accentSoft`、
  // 13px・行の高さ 1.7、アイコン 20）

  /// 期限の案内の余白。
  static const EdgeInsets noticePadding = EdgeInsets.all(14);

  /// 期限の案内の、アイコンと文の間隔。
  static const double noticeGap = 10;

  /// 期限の案内の角丸。
  static const double noticeRadius = 12;

  /// 期限の案内のアイコンの大きさ。
  static const double noticeIconSize = 20;

  /// 期限の案内の文字の大きさ。
  static const double noticeFontSize = 13;

  /// 期限の案内の行の高さ。
  static const double noticeHeight = 1.7;

  // 「予約をキャンセルする」（`min-height:48px`、accent の 15px 700）

  /// 「予約をキャンセルする」の最小の高さ。
  static const double cancelButtonHeight = 48;

  /// 「予約をキャンセルする」の文字の大きさ（700）。
  static const double cancelButtonFontSize = 15;

  /// 「予約をキャンセルする」の処理中の進行表示の大きさ。
  static const double cancelProgressSize = 16;

  /// 「予約をキャンセルする」の処理中の進行表示の線の太さ。
  static const double cancelProgressStrokeWidth = 2;

  /// ボタンの並びの間隔（`gap:10px`）。
  static const double actionsGap = 10;
}
