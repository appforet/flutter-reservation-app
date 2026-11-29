import 'package:flutter/painting.dart';

/// お店の画面の寸法と文字の大きさ。デザイン案の inline style の値を名前付きの定数に
/// したもの（要件 5、技術的な決定 1）。画面に共通の部品の寸法は `AppSizes` にある。
///
/// デザイン案: docs/design/ShopInfo.dc.html
abstract final class ShopSizes {
  /// 本文の下の余白。デザイン案は 32（`padding:8px 16px 32px`、`AppSizes.pagePadding`
  /// と同じ）だが、いちばん下の院内の様子の枠は地の色が付いていて、下のタブの線に
  /// 近く見えるので、お店の画面だけ 16 広げる（#150 で利用者と決めた）。
  static const double pageBottomPadding = 48;

  /// 本文のまとまり（店名・ボタン・欄）の間隔（`gap:24px`）。
  static const double sectionGap = 24;

  /// 欄の余白（`padding:4px 16px`）。
  static const EdgeInsets infoCardPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 4,
  );

  /// 欄の行と線の間隔（`section` の `gap:4px`）。
  static const double infoGap = 4;

  /// 欄の 1 行の余白（`padding:12px 0`）。
  static const EdgeInsets infoRowPadding = EdgeInsets.symmetric(vertical: 12);

  /// 欄の 1 行のアイコンと文字の間隔（`gap:12px`）。
  static const double infoRowGap = 12;

  /// 欄の 1 行のアイコンの大きさ（`svg width="20"`）。
  static const double infoIconSize = 20;

  /// 欄の 1 行の名前と中身の間隔（`gap:2px`）。
  static const double infoLabelGap = 2;

  /// 欄の 1 行の名前の文字の大きさ。
  static const double infoLabelFontSize = 12;

  /// 欄の 1 行の中身の文字の大きさ。
  static const double infoValueFontSize = 15;

  /// 欄の 1 行の中身の行の高さ。
  static const double infoValueLineHeight = 1.6;

  /// 欄の行の間の線の太さ。
  static const double dividerThickness = 1;

  /// 「地図」「院長紹介」の欄の、見出しと中身の間隔（`section` の `gap:12px`）。
  static const double headedSectionGap = 12;

  /// 地図の代わりの枠の高さ（`height:180px`）。角丸は `AppSizes.cardRadius`（16）。
  static const double mapHeight = 180;

  /// 仮の枠（地図・院長の写真）のアイコンの大きさ（`svg width="26"`）。
  static const double placeholderIconSize = 26;

  /// 仮の枠のアイコンと文字の間隔（`gap:6px`）。
  static const double placeholderGap = 6;

  /// 地図の代わりの枠の文字の大きさ（`font-size:12px`）。
  static const double mapPlaceholderFontSize = 12;

  /// 院長紹介のカードの余白（`padding:16px`）。
  static const EdgeInsets directorCardPadding = EdgeInsets.all(16);

  /// 院長紹介のカードの、写真と文字の間隔（`gap:14px`）。
  static const double directorCardGap = 14;

  /// 院長の写真の丸い枠の大きさ（`width:84px;height:84px;border-radius:42px`）。
  static const double directorPhotoSize = 84;

  /// 院長の写真の枠の文字の大きさ（`font-size:10px`）。
  static const double directorPhotoFontSize = 10;

  /// 院長紹介の文字の行の間隔（`gap:6px`）。
  static const double directorTextGap = 6;

  /// 院長紹介の役職（「院長」）の文字の大きさ（`font-size:12px`、sub）。
  static const double directorRoleFontSize = 12;

  /// 院長の名前の文字の大きさ（`font-size:17px;font-weight:700`、Zen Maru Gothic）。
  static const double directorNameFontSize = 17;

  /// 院長の紹介文の文字の大きさ（`font-size:13px`）。
  static const double directorProfileFontSize = 13;

  /// 院長の紹介文の行の高さ（`line-height:1.75`）。
  static const double directorProfileLineHeight = 1.75;

  /// 院内の様子の、写真の代わりの枠の間隔（`grid` の `gap:8px`。3 列）。
  static const double interiorGap = 8;

  /// 院内の様子の、写真の代わりの枠の高さ（`height:104px`）。
  static const double interiorTileHeight = 104;

  /// 院内の様子の、写真の代わりの枠の角丸（`border-radius:12px`）。
  static const double interiorTileRadius = 12;

  /// 院内の様子の、写真の代わりの枠の文字の大きさ（`font-size:12px`）。
  static const double interiorTileFontSize = 12;
}
