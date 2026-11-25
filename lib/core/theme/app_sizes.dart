import 'package:flutter/painting.dart';

/// 部品の寸法と文字の大きさ。デザイン案（`docs/design/`）の inline style の値を
/// 名前付きの定数にしたもの（要件 5、技術的な決定 1）。
///
/// 高さは最小の値として使う（`minHeight`）。文字の大きさを上げたときは部品が伸び、
/// 文字がはみ出したり切れたりしないようにする。
abstract final class AppSizes {
  /// 触れる部分の最小の幅と高さ（44×44 以上）。
  static const double tapTarget = 44;

  // 主ボタン（`min-height:54px;border-radius:14px;font-size:16px;font-weight:700`）

  /// 主ボタンの最小の高さ。
  static const double primaryButtonHeight = 54;

  /// ボタンの角丸（主ボタン・枠線のボタンで共通）。
  static const double buttonRadius = 14;

  /// ボタンの文字の大きさ。
  static const double buttonFontSize = 16;

  /// ボタンの文字の太さ。
  static const FontWeight buttonFontWeight = FontWeight.w700;

  // 枠線のボタン（`height:52px;border:1.5px solid primary` と `border:1px solid line`）

  /// 枠線のボタンの最小の高さ。
  static const double outlinedButtonHeight = 52;

  /// メインの色の枠線のボタンの、枠線の太さ。
  static const double outlinedButtonBorderWidth = 1.5;

  /// 控えめな枠線のボタン（line の枠線・ink の文字）の、枠線の太さ。
  static const double neutralButtonBorderWidth = 1;

  /// 控えめな枠線のボタンの文字の大きさ（500）。
  static const double neutralButtonFontSize = 15;

  // 入力欄（`height:52px;padding:0 14px;border:1px solid line;`
  // `border-radius:12px;font-size:16px`）

  /// 入力欄の最小の高さ。
  static const double inputHeight = 52;

  /// 入力欄の角丸。
  static const double inputRadius = 12;

  /// 入力欄の枠線の太さ。
  static const double inputBorderWidth = 1;

  /// 入力欄の左右の余白。
  static const double inputHorizontalPadding = 14;

  /// 入力欄の文字の大きさ。
  static const double inputFontSize = 16;

  /// 入力欄の名前（ラベル）の文字の大きさ（700）。
  static const double fieldLabelFontSize = 14;

  /// ラベル・入力欄・補足の文の間隔。
  static const double fieldGap = 6;

  /// 入力欄の下の補足の文の文字の大きさ。
  static const double helperFontSize = 12;

  // 必須の印（`font-size:11px;padding:2px 6px;border-radius:6px`）

  /// 必須の印の文字の大きさ（700）。
  static const double requiredMarkFontSize = 11;

  /// 必須の印の角丸。
  static const double requiredMarkRadius = 6;

  /// 必須の印の余白。
  static const EdgeInsets requiredMarkPadding = EdgeInsets.symmetric(
    horizontal: 6,
    vertical: 2,
  );

  // カード（`background:surface;border:1px solid line;border-radius:16px`）

  /// カードの角丸。
  static const double cardRadius = 16;

  // 状態のバッジ（`font-size:12px;font-weight:700;padding:3px 8px;border-radius:8px`）

  /// バッジの文字の大きさ（700）。
  static const double badgeFontSize = 12;

  /// バッジの角丸。
  static const double badgeRadius = 8;

  /// バッジの余白。
  static const EdgeInsets badgePadding = EdgeInsets.symmetric(
    horizontal: 8,
    vertical: 3,
  );

  // セクションの見出し（h2 `font-size:18px` とリンク `font-size:13px;min-height:44px`）

  /// セクションの見出しの文字の大きさ（Zen Maru Gothic 700）。
  static const double sectionTitleFontSize = 18;

  /// セクションの見出しの右のリンクの文字の大きさ（500）。
  static const double sectionLinkFontSize = 13;

  /// セクションの見出しの右のリンクの矢印の大きさ。
  static const double sectionLinkIconSize = 16;

  // 上部のバー（`padding:8px`、戻るは 44×44・角丸 12、h1 `font-size:17px`）

  /// 上部のバーの題名の文字の大きさ（Zen Maru Gothic 700）。
  static const double topBarTitleFontSize = 17;

  /// 上部のバーの余白。
  static const double topBarPadding = 8;

  /// 上部のバーの戻るの角丸。
  static const double topBarButtonRadius = 12;

  /// 上部のバーの戻るのアイコンの大きさ。
  static const double topBarIconSize = 24;

  // 予約の流れのステップ表示（`padding:4px 24px 16px`、丸は 28×28、名前は 12px 700）

  /// ステップ表示の丸の大きさ。
  static const double stepCircleSize = 28;

  /// ステップ表示の丸の中の数字の大きさ（700）。
  static const double stepNumberFontSize = 14;

  /// ステップ表示の済んだ手順のチェックの大きさ。
  static const double stepCheckIconSize = 16;

  /// ステップ表示のまだの手順の丸の枠線の太さ。
  static const double stepCircleBorderWidth = 1.5;

  /// ステップ表示の手順の名前の文字の大きさ（700）。
  static const double stepLabelFontSize = 12;

  /// ステップ表示の 1 つの手順の幅。
  static const double stepWidth = 64;

  /// ステップ表示の手順をつなぐ線の太さ。
  static const double stepConnectorThickness = 2;

  /// ステップ表示の丸と名前の間隔。
  static const double stepLabelGap = 4;

  /// ステップ表示の余白。
  static const EdgeInsets stepsPadding = EdgeInsets.fromLTRB(24, 4, 24, 16);
}
