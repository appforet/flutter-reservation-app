import 'package:flutter/painting.dart';

/// アプリの色（21 色）。デザイン案（`docs/2-basic-design/design/`）の色を、デザイン案の名前のまま
/// 置く（技術的な決定 1）。
///
/// 内訳:
/// - 配色「森グリーン」の 12 色（[bg]・[surface]・[ink]・[sub]・[primary]・[pd]・
///   [soft]・[line]・[accent]・[accentSoft]・[berry]・[onp]）
/// - あとから足されたデザイン案の 3 枚で、配色に足された 2 色（[danger]・[dangerSoft]）
/// - アプリで足した 2 色（[accentText]・[hint]）
/// - デザイン案に直接の値で書かれていた 5 色（[toastIcon]・[scrim]・[dialogShadow]・
///   [saturday]・[sunday]）
///
/// 画面には直接の色の値（`Color(0x…)`）を書かず、ここの定数を使う。
/// 配色を切り替える仕組みは作らない（森グリーンだけ、L2）。
abstract final class AppColors {
  /// 画面の地。中立のバッジと、ダイアログの内容の箱の地。
  static const Color bg = Color(0xFFF5F7F2);

  /// カード・入力欄・下のタブ・ダイアログ・ボトムシートの地。
  static const Color surface = Color(0xFFFFFFFF);

  /// 本文の文字。成功とお知らせの通知（トースト）の地。
  static const Color ink = Color(0xFF1F2A24);

  /// 補足の文字・アイコン、選んでいないタブの文字。
  static const Color sub = Color(0xFF56635B);

  /// メインの色（主ボタン・今の手順・選んだ予約枠・入力欄のフォーカスの枠）。
  static const Color primary = Color(0xFF3D7A5A);

  /// メインの濃い色（リンク・選んでいるタブの文字・料金・[soft] の地の上の文字）。
  static const Color pd = Color(0xFF2C5C43);

  /// メインの薄い色（「予約確定」のバッジ・選んでいるタブの印・写真の代わりの枠・
  /// マイページの「ご予約中」）。
  static const Color soft = Color(0xFFE4EFE7);

  /// 区切りの線・枠線。
  static const Color line = Color(0xFFDCE3DD);

  /// 差し色（入力欄のエラーと注意。文字・アイコン・枠線）。
  ///
  /// ログアウト・予約のキャンセル・メニューの削除の文字やアイコン、ロゴの実にも使う。
  /// [accentSoft] の地の上で使うのはアイコンだけ（予約詳細のキャンセル期限の案内の
  /// アイコン、破棄のダイアログ（D-09）のアイコン）。文字は [accentText] にする
  /// （デモ用スタッフの帯は、アイコンも [accentText]）。
  static const Color accent = Color(0xFFB4472E);

  /// [accent] の薄い地（「必須」の印・予約詳細のキャンセル期限の案内・破棄のダイアログ
  /// （D-09）のアイコンの丸・デモ用スタッフの帯）。
  static const Color accentSoft = Color(0xFFF6E4DE);

  /// [accentSoft] の地の上に置く差し色の文字（「必須」の印・デモ用スタッフの帯の文字と
  /// アイコン）。
  ///
  /// デザイン案にない色。デザイン案の [accent] は [accentSoft] の上で 4.40:1 となり、
  /// 小さな文字に求められる WCAG AA の 4.5:1 に届かないため、同じ色相で少し濃くした
  /// （4.91:1）。白の地の上の文字や枠線には [accent] を使う。
  static const Color accentText = Color(0xFFA8422B);

  /// 入力欄のプレースホルダー（入力の例の文字。Material の `hintText`）。
  ///
  /// デザイン案にない色（デザイン案はブラウザの既定の色）。入力した文字（[ink]）と
  /// 見分けやすくするため、[sub] より薄くした（#236）。入力欄の地（[surface]）の上で
  /// 4.72:1 で、小さな文字に求められる WCAG AA の 4.5:1 を保つ。
  static const Color hint = Color(0xFF6B766F);

  /// 実の色。今は使っていない（デザイン案の配色にある色。ロゴの実は [accent] で描く）。
  static const Color berry = Color(0xFFEE8E72);

  /// [primary] と [danger] の地の上の文字・アイコン。
  static const Color onp = Color(0xFFFFFFFF);

  /// 危険な操作・失敗の色（危険なダイアログの主ボタンの地と上のアイコン、注意の
  /// ダイアログ（予約の重複 D-05）の上のアイコン、失敗の通知の地、スタッフの予約一覧の
  /// キャンセルのボタンの文字）。
  ///
  /// あとから足された 3 枚（`DialogsUser`・`DialogsAdmin`・`SheetsToasts`）の色。
  /// 取り返しのつかない操作と、失敗・注意の知らせに使う。入力欄のエラーの色は
  /// [accent] のまま（`ColorScheme.error`）。
  static const Color danger = Color(0xFFB23A2E);

  /// [danger] の薄い地（危険な操作と、注意の知らせ（予約の重複 D-05）のダイアログの
  /// アイコンの丸）。
  static const Color dangerSoft = Color(0xFFF8E3E0);

  /// [ink] の地の通知（成功・お知らせ）のアイコンの色。
  ///
  /// 配色（森グリーンの 12 色と [danger]・[dangerSoft]）には含まれず、デザイン案
  /// （`SheetsToasts.dc.html` の T-02・T-03）に固定の値で書かれている。
  static const Color toastIcon = Color(0xFF9FD8B4);

  /// ダイアログとボトムシートの後ろの暗い幕（`rgba(25,32,28,0.55)`。`DialogsUser.dc.html`）。
  static const Color scrim = Color(0x8C19201C);

  /// ダイアログの影（`box-shadow:0 18px 48px rgba(0,0,0,0.25)`）。
  static const Color dialogShadow = Color(0x40000000);

  /// 土曜の文字（日時選択の表の見出しと、スタッフの予約一覧の日付）。
  ///
  /// 配色（森グリーンの 12 色と [danger]・[dangerSoft]）には含まれず、デザイン案
  /// （`BookDate.dc.html`）に固定の値で書かれている。
  static const Color saturday = Color(0xFF2F5D9A);

  /// 日曜・祝日の文字（日時選択の表の見出しと、スタッフの予約一覧の日付。[saturday] と
  /// 同じく固定の値）。
  static const Color sunday = Color(0xFFB03A2E);
}
