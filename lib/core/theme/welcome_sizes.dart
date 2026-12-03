import 'package:flutter/painting.dart';

/// ようこその画面の寸法と文字の大きさ。デザイン案の inline style の値を名前付きの
/// 定数にしたもの（#87 の技術的な決定 1）。画面に共通の部品の寸法は `AppSizes` にある。
///
/// デザイン案: docs/2-basic-design/design/Welcome.dc.html
abstract final class WelcomeSizes {
  /// 写真の場所の高さ（`height:400px`）。
  static const double heroHeight = 400;

  /// ロゴの枠の大きさ（`width:76px;height:76px`）。
  static const double logoBoxSize = 76;

  /// ロゴの枠の角丸（`border-radius:22px`）。
  static const double logoBoxRadius = 22;

  /// ロゴの枠の左の位置（`left:24px`）。
  static const double logoBoxLeft = 24;

  /// ロゴの枠が写真の場所の下にはみ出す長さ（`bottom:-36px`）。
  static const double logoBoxOverhang = 36;

  /// ロゴの枠の影（`box-shadow:0 6px 18px rgba(0,0,0,0.12)`）。
  static const BoxShadow logoBoxShadow = BoxShadow(
    color: Color(0x1F000000),
    offset: Offset(0, 6),
    blurRadius: 18,
  );

  /// ロゴの大きさ（`svg width="54"`）。
  static const double logoSize = 54;

  /// 本文の余白（`padding:56px 24px 40px`）。
  static const EdgeInsets bodyPadding = EdgeInsets.fromLTRB(24, 56, 24, 40);

  /// 本文の見出し・説明・ボタンの間隔（`gap:12px`）。
  static const double bodyGap = 12;

  /// 見出しの文字の大きさ（`font-size:26px`）。
  static const double titleFontSize = 26;

  /// 見出しの行の高さ（`line-height:1.45`）。
  static const double titleLineHeight = 1.45;

  /// 説明の文字の大きさ（`font-size:15px`）。
  static const double leadFontSize = 15;

  /// 説明の行の高さ（`line-height:1.8`）。
  static const double leadLineHeight = 1.8;

  /// ボタンの間隔（`gap:12px`）。
  static const double buttonGap = 12;

  /// 「登録せずにお店の情報を見る」の文字の大きさ（`font-size:14px`）。
  static const double shopLinkFontSize = 14;
}
