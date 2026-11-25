import 'package:flutter/painting.dart';

/// アプリの色。デザイン案（`docs/design/`）の配色「森グリーン」の 12 色を、
/// デザイン案の名前のまま置く（技術的な決定 1）。
///
/// 画面には直接の色の値（`Color(0x…)`）を書かず、ここの定数を使う。
/// 配色を切り替える仕組みは作らない（森グリーンだけ、L2）。
abstract final class AppColors {
  /// 画面の地。
  static const Color bg = Color(0xFFF5F7F2);

  /// カード・入力欄・下のタブの地。
  static const Color surface = Color(0xFFFFFFFF);

  /// 本文の文字。
  static const Color ink = Color(0xFF1F2A24);

  /// 補足の文字・アイコン。
  static const Color sub = Color(0xFF56635B);

  /// メインの色（主ボタン・今の手順・選んだ予約枠）。
  static const Color primary = Color(0xFF3D7A5A);

  /// メインの濃い色（リンク・選んでいるタブの文字・料金）。
  static const Color pd = Color(0xFF2C5C43);

  /// メインの薄い色（「予約確定」のバッジ・選んでいるタブの地）。
  static const Color soft = Color(0xFFE4EFE7);

  /// 区切りの線・枠線。
  static const Color line = Color(0xFFDCE3DD);

  /// 差し色（必須の印・注意・エラー）。
  static const Color accent = Color(0xFFB4472E);

  /// [accent] の薄い地。
  static const Color accentSoft = Color(0xFFF6E4DE);

  /// 実の色（イラストの飾り）。
  static const Color berry = Color(0xFFEE8E72);

  /// [primary] の上の文字。
  static const Color onp = Color(0xFFFFFFFF);

  /// 日時選択の表の、土曜の見出しの文字。
  ///
  /// 配色の 12 色には含まれず、デザイン案（`BookDate.dc.html`）に固定の値で書かれている。
  static const Color saturday = Color(0xFF2F5D9A);

  /// 日時選択の表の、日曜・祝日の見出しの文字（[saturday] と同じく固定の値）。
  static const Color sunday = Color(0xFFB03A2E);
}
