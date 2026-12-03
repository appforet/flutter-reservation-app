/// プロフィール編集の画面の寸法。デザイン案の inline style の値を名前付きの定数に
/// したもの（技術的な決定 1）。
///
/// 画面に共通の部品の寸法は `AppSizes` にある（本文の余白 `pagePadding`、欄の間隔
/// `formGap`、入力欄の高さ `inputHeight` など）。ここには、この画面にだけ出る値を置く。
///
/// デザイン案: docs/2-basic-design/design/ProfileEdit.dc.html
abstract final class ProfileEditSizes {
  /// 姓と名・セイとメイを横に並べるときの間隔（`grid-template-columns:repeat(2,1fr);gap:12px`）。
  static const double nameColumnGap = 12;

  /// お身体についての欄の、最初から取っておく行数（`height:120px;font-size:16px;`
  /// `line-height:1.6;padding:12px 14px`。4 行と上下の余白で、120 より少し高くなる）。
  /// 文字の大きさはほかの入力欄と同じ 16（デザイン案も、PR #141 のレビューで 15 から
  /// 16 に直した。iOS Safari は、16 より小さい入力欄を押すと画面を拡大するため）。
  static const int bodyNoteMinLines = 4;
}
