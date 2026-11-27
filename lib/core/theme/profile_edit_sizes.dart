/// プロフィール編集の画面の寸法。デザイン案の inline style の値を名前付きの定数に
/// したもの（技術的な決定 1）。
///
/// 画面に共通の部品の寸法は `AppSizes` にある（本文の余白 `pagePadding`、欄の間隔
/// `formGap`、入力欄の高さ `inputHeight` など）。ここには、この画面にだけ出る値を置く。
///
/// デザイン案: docs/design/ProfileEdit.dc.html
abstract final class ProfileEditSizes {
  /// 姓と名・セイとメイを横に並べるときの間隔（`grid-template-columns:repeat(2,1fr);gap:12px`）。
  static const double nameColumnGap = 12;

  /// お身体についての欄の、最初から取っておく行数（`height:120px;font-size:15px;`
  /// `line-height:1.6;padding:12px 14px`。15 × 1.6 × 4 行 + 上下の余白 24 ≒ 120）。
  /// 文字の大きさは、ほかの入力欄と同じ 16 にする（デザイン案の 15 は使わない）。
  static const int bodyNoteMinLines = 4;
}
