import 'package:flutter/painting.dart';

/// お店の画面の寸法と文字の大きさ。デザイン案の inline style の値を名前付きの定数に
/// したもの（要件 5、技術的な決定 1）。画面に共通の部品の寸法は `AppSizes` にある。
///
/// デザイン案: docs/design/ShopInfo.dc.html
abstract final class ShopSizes {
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
}
