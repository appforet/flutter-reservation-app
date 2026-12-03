import 'package:flutter/painting.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';

/// スタッフの予約一覧の寸法と文字の大きさ。デザイン案の inline style の値を名前付きの
/// 定数にしたもの（要件 5、技術的な決定 1）。画面に共通の部品の寸法は `AppSizes` にある。
///
/// デザイン案: docs/2-basic-design/design/AdminReservations.dc.html
abstract final class StaffReservationsSizes {
  /// 本文のまとまりの間隔（`gap:16px`）。
  static const double sectionGap = 16;

  /// 年月の文字（`font-size:16px;font-weight:700` Zen Maru Gothic）。
  static const double monthFontSize = 16;

  /// 年月の右のリンクの文字（`font-size:13px;font-weight:700`）。
  static const double monthLinkFontSize = 13;

  /// 年月の右のリンクのアイコン（`svg width="18"`）。
  static const double monthLinkIconSize = 18;

  /// 年月の右のリンクのアイコンと文字の間隔（`gap:6px`）。
  static const double monthLinkGap = 6;

  /// 週の日付の札の幅の上限（`width:48px`）。画面の幅に 7 日が収まらないときは狭める。
  static const double dayMaxWidth = 48;

  /// 週の日付の札の高さ（`height:64px`）。
  static const double dayHeight = 64;

  /// 週の日付の札の角丸（`border-radius:14px`）。
  static const double dayRadius = 14;

  /// 週の日付の札どうしの間隔（`gap:8px`）。
  static const double dayGap = 8;

  /// 週の日付の札の中の行の間隔（`gap:2px`）。
  static const double dayLineGap = 2;

  /// 週の日付の札の曜日の文字（`font-size:11px`）。
  static const double dayWeekdayFontSize = 11;

  /// 週の日付の札の日の文字（`font-size:18px;font-weight:700`）。
  static const double dayNumberFontSize = 18;

  /// 週の日付の札の日の行の高さ（文字の大きさに対する倍率）。曜日・日・件数の 3 行が
  /// 札の高さ（64）に収まるように、本文の既定の行の高さより詰める。
  static const double dayNumberLineHeight = 1.2;

  /// 週の日付の札の件数・「休」の文字（`font-size:10px`）。
  static const double dayCountFontSize = 10;

  /// 状態での絞り込みの札の高さ（`min-height:40px`）。
  static const double filterHeight = 40;

  /// 状態での絞り込みの札の上下の、押せる余白。見た目の高さ（[filterHeight]）に足して、
  /// 押せる範囲を [AppSizes.tapTarget]（44）にする。
  static const double filterTapPadding =
      (AppSizes.tapTarget - filterHeight) / 2;

  /// 状態での絞り込みの札の左右の余白（`padding:0 14px`）。
  static const double filterHorizontalPadding = 14;

  /// 状態での絞り込みの札の角丸（`border-radius:20px`）。
  static const double filterRadius = 20;

  /// 状態での絞り込みの文字（`font-size:13px;font-weight:700`）。
  static const double filterFontSize = 13;

  /// 状態での絞り込みの札どうしの間隔（`gap:8px`）。
  static const double filterGap = 8;

  /// その日の件数と空きの枠数の余白（`padding:10px 14px`）。
  static const EdgeInsets summaryPadding = EdgeInsets.symmetric(
    horizontal: 14,
    vertical: 10,
  );

  /// その日の件数と空きの枠数の角丸（`border-radius:12px`）。
  static const double summaryRadius = 12;

  /// その日の件数と空きの枠数のアイコンと文字の間隔（`gap:8px`）。
  static const double summaryGap = 8;

  /// その日の件数と空きの枠数のアイコン（`svg width="18"`）。
  static const double summaryIconSize = 18;

  /// その日の件数と空きの枠数の文字（`font-size:13px`）。
  static const double summaryFontSize = 13;

  /// 予約のカードの行の余白（`padding:14px 16px`）。
  static const EdgeInsets rowPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 14,
  );

  /// 予約のカードの行の中の間隔（`gap:14px`）。
  static const double rowGap = 14;

  /// 予約のカードの行の区切りの字下げ（`margin-left:16px`）。
  static const double rowDividerIndent = 16;

  /// 時刻の列の幅（`width:48px`）。
  static const double timeColumnWidth = 48;

  /// 開始時刻の文字（`font-size:16px;font-weight:700`）。
  static const double startTimeFontSize = 16;

  /// 終了時刻の文字（`font-size:11px`）。
  static const double endTimeFontSize = 11;

  /// 時刻の右の縦の線の幅（`width:3px`）。
  static const double barWidth = 3;

  /// 時刻の右の縦の線の角丸（`border-radius:2px`）。
  static const double barRadius = 2;

  /// お名前とメニューの行の間隔（`gap:4px`）。
  static const double textGap = 4;

  /// お名前の文字（`font-size:15px;font-weight:700`）。
  static const double customerNameFontSize = 15;

  /// メニューの文字（`font-size:12px`）。
  static const double menuFontSize = 12;

  /// 右の「キャンセル」の角丸（電話のボタンと同じ `border-radius:12px`）。
  static const double cancelRadius = 12;

  /// 右の「キャンセル」の左右の余白。
  static const double cancelHorizontalPadding = 10;

  /// 右の「キャンセル」の文字（状態の札と同じ `font-size:12px;font-weight:700`）。
  static const double cancelFontSize = 12;

  /// 右の「キャンセル」の文字の太さ（`font-weight:700`）。
  static const FontWeight cancelFontWeight = FontWeight.w700;

  /// 右の「キャンセル」の処理中の進行表示の大きさ。
  static const double cancelProgressSize = 14;

  /// その日に予約がないときの文字（予約の行のお名前と同じ `font-size:15px`）。
  static const double emptyFontSize = 15;

  /// その日に予約がないときの上下の余白。
  static const double emptyVerticalPadding = 24;
}
