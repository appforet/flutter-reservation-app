import 'package:flutter/painting.dart';

/// 管理者のホームの寸法と文字の大きさ。デザイン案の inline style の値を名前付きの
/// 定数にしたもの（#87 要件 5、技術的な決定 1）。画面に共通の部品の寸法は `AppSizes`、
/// 本日のスケジュールの行の寸法は `StaffReservationsSizes` にある。
///
/// デザイン案: docs/design/AdminDashboard.dc.html
abstract final class StaffHomeSizes {
  /// 本文の余白（`padding:8px 16px 32px`）。
  static const EdgeInsets bodyPadding = EdgeInsets.fromLTRB(16, 8, 16, 32);

  /// 本文のまとまりの間隔（`gap:24px`）。
  static const double sectionGap = 24;

  /// 見出しとその中身の間隔（`section` の `gap:12px`）。
  static const double sectionContentGap = 12;

  /// 「本日」と日付の間隔（`gap:2px`）。
  static const double dateGap = 2;

  /// 「本日」の文字（`font-size:13px`）。
  static const double dateLabelFontSize = 13;

  /// 本日の日付の文字（`font-size:22px;font-weight:700` Zen Maru Gothic）。
  static const double dateFontSize = 22;

  /// 数の欄どうしの間隔（`gap:8px`）。
  static const double statGap = 8;

  /// 数の欄の余白（`padding:14px 12px`）。角丸と枠線はカードと同じ。
  static const EdgeInsets statPadding = EdgeInsets.symmetric(
    horizontal: 12,
    vertical: 14,
  );

  /// 数の欄の見出しと数の間隔（`gap:6px`）。
  static const double statInnerGap = 6;

  /// 数の欄の見出しの文字（`font-size:12px`）。
  static const double statLabelFontSize = 12;

  /// 数の文字（`font-size:28px;font-weight:700`）。
  static const double statValueFontSize = 28;

  /// 数の単位（「件」「枠」）の文字（`font-size:13px`）。
  static const double statUnitFontSize = 13;

  /// 数と単位の間隔（`gap:2px`）。
  static const double statUnitGap = 2;

  /// 管理メニューのボタンどうしの間隔（`gap:10px`）。
  static const double menuGap = 10;

  /// 管理メニューのボタンの余白（`padding:16px`）。
  static const double menuPadding = 16;

  /// 管理メニューのボタンの高さの最小（`min-height:96px`）。
  static const double menuMinHeight = 96;

  /// 管理メニューのボタンのアイコンと文字の間隔（`gap:10px`）。
  static const double menuInnerGap = 10;

  /// 管理メニューのボタンのアイコンの地（`width:40px;height:40px;border-radius:12px`）。
  static const double menuIconBoxSize = 40;

  /// 管理メニューのボタンのアイコンの地の角丸（`border-radius:12px`）。
  static const double menuIconBoxRadius = 12;

  /// 管理メニューのボタンのアイコン（`svg width="22"`）。
  static const double menuIconSize = 22;

  /// 管理メニューのボタンの文字（`font-size:14px;font-weight:700`）。
  static const double menuFontSize = 14;
}
