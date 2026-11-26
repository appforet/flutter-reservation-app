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

  /// ボタンの文字の前のアイコンの大きさ（`svg width="20"`）。処理中の進行表示も同じ大きさ。
  static const double buttonIconSize = 20;

  /// ボタンのアイコンと文字の間隔（`gap:8px`）。
  static const double buttonIconGap = 8;

  /// ボタンの処理中の進行表示の線の太さ。
  static const double buttonProgressStrokeWidth = 2;

  /// 縦に並べたボタンの間隔（`gap:10px`）。
  static const double buttonGap = 10;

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

  /// 入力欄の右の単位（料金の「円」）の文字の大きさ（sub の色。`font-size:15px`）。
  static const double inputSuffixFontSize = 15;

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

  /// 上部のバーの高さ（戻るの 44 と上下の余白）。
  static const double topBarHeight = tapTarget + topBarPadding * 2;

  /// 上部のバーの戻るの角丸。
  static const double topBarButtonRadius = 12;

  /// 上部のバーの戻るのアイコンの大きさ。
  static const double topBarIconSize = 24;

  // 上部のバーの「管理者」の印（`font-size:11px;font-weight:700;padding:2px 7px;`
  // `border-radius:6px;background:ink;color:surface`、題名との間は `gap:8px`）

  /// 上部のバーの印の文字の大きさ（700）。
  static const double topBarBadgeFontSize = 11;

  /// 上部のバーの印の角丸。
  static const double topBarBadgeRadius = 6;

  /// 上部のバーの印の余白。
  static const EdgeInsets topBarBadgePadding = EdgeInsets.symmetric(
    horizontal: 7,
    vertical: 2,
  );

  /// 上部のバーの題名と印の間隔。
  static const double topBarBadgeGap = 8;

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

  // 画面の本文（`padding:8px 16px 32px`）と、ログイン・新規登録の見出し・説明

  /// 画面の本文の余白。
  static const EdgeInsets pagePadding = EdgeInsets.fromLTRB(16, 8, 16, 32);

  /// 画面の本文の大見出しの文字の大きさ（Zen Maru Gothic 700。ログインの「ログイン」）。
  static const double pageTitleFontSize = 26;

  /// 大見出しと説明の間隔（`gap:8px`）。
  static const double pageTitleGap = 8;

  /// 見出しの下の説明の文字の大きさ（sub の色）。
  static const double leadFontSize = 14;

  /// 見出しの下の説明の行の高さ。
  static const double leadLineHeight = 1.7;

  /// 入力欄を縦に並べた間隔（`form` の `gap:18px`）。
  static const double formGap = 18;

  /// ログイン画面のまとまり（見出し・入力欄・区切り・ボタン）の間隔（`gap:26px`）。
  static const double loginSectionGap = 26;

  /// 新規登録画面のまとまり（説明・入力欄）の間隔（`gap:22px`）。
  static const double signupSectionGap = 22;

  /// 区切りの線の中の文字（「または」）の大きさ。
  static const double dividerLabelFontSize = 13;

  /// 区切りの線と文字の間隔。
  static const double dividerLabelGap = 12;

  /// 文の中のリンク（「新規登録」）と、その前の文の文字の大きさ。
  static const double inlineLinkFontSize = 14;

  /// 文の中のリンクと、その前の文の間隔（`gap:4px`）。
  static const double inlineLinkGap = 4;

  /// 入力欄の右のアイコン（パスワードの表示の切り替え）の大きさ。
  static const double inputIconSize = 22;

  // メニュー管理（docs/design/AdminMenu.dc.html）

  /// 「新しいメニューを登録」と一覧のカードの間隔（`gap:14px`）。
  static const double menuListGap = 14;

  /// メニューの行の余白（`padding:12px`。並び替えのつまみは置かない）。
  static const EdgeInsets menuRowPadding = EdgeInsets.all(12);

  /// メニューの行の、画像・文字・右端の間隔（`gap:10px`）。
  static const double menuRowGap = 10;

  /// メニューの行の区切りの線の、左の空き（画像の左端にそろえる）。
  static const double menuRowDividerIndent = 12;

  /// メニューの行の画像の大きさ（56×56）。
  static const double menuThumbnailSize = 56;

  /// メニューの行の画像の角丸。
  static const double menuThumbnailRadius = 10;

  /// メニューの行の名前の文字の大きさ（700）。
  static const double menuRowNameFontSize = 15;

  /// メニューの行の所要時間と料金の文字の大きさ（sub の色）。
  static const double menuRowDetailFontSize = 12;

  /// メニューの行の、名前と所要時間・料金の間隔（`gap:4px`）。
  static const double menuRowTextGap = 4;

  /// メニューの行の、名前と印（「非公開」）の間隔（`gap:6px`）。
  static const double menuRowBadgeGap = 6;

  // メニュー登録（docs/design/AdminMenuEdit.dc.html）

  /// メニュー登録の、画像・入力欄・ボタンのまとまりの間隔（`gap:20px`）。
  static const double menuEditSectionGap = 20;

  /// 切り替えボタン（所要時間）の外枠の余白と、ボタンどうしの間隔（`padding:4px;gap:4px`）。
  static const double segmentedPadding = 4;

  /// 切り替えボタンの外枠の角丸。
  static const double segmentedRadius = 12;

  /// 切り替えボタンの 1 つの角丸。
  static const double segmentRadius = 10;

  /// 切り替えボタンの文字の大きさ（700）。
  static const double segmentFontSize = 14;

  /// 主ボタンと、その下の文字だけのボタン（「このメニューを削除」）の間隔（`gap:6px`）。
  static const double textButtonGap = 6;

  /// 文字だけのボタンの最小の高さ。
  static const double textButtonHeight = 48;

  /// 文字だけのボタンの文字の大きさ（700）。
  static const double textButtonFontSize = 15;

  /// メニュー登録の、画像を追加する枠の高さ（`height:180px`）。
  static const double imageUploadHeight = 180;

  /// 画像を追加する枠の角丸。
  static const double imageUploadRadius = 16;

  /// 画像を追加する枠の破線の太さ（`border:2px dashed line`）。
  static const double imageUploadBorderWidth = 2;

  /// 画像を追加する枠の破線の、線の長さと間の長さ。
  static const double imageUploadDash = 6;

  /// 画像を追加する枠の中の、アイコン・文字の間隔（`gap:8px`）。
  static const double imageUploadGap = 8;

  /// 画像を追加する枠のカメラのアイコンの大きさ。
  static const double imageUploadIconSize = 30;

  /// 画像を追加する枠の「メニュー画像を追加」の文字の大きさ（700）。
  static const double imageUploadLabelFontSize = 14;

  /// 画像を追加する枠の「推奨サイズ …」の文字の大きさ（sub の色）。
  static const double imageUploadNoteFontSize = 12;

  // メニューの画像の枠（プレースホルダ。`background:soft;gap:6px`）

  /// 小さい枠のアイコンの大きさ。
  static const double placeholderIconSize = 20;

  /// 小さい枠の文字（「画像」）の大きさ（500）。
  static const double placeholderLabelFontSize = 10;

  /// 大きい枠のアイコンの大きさ。
  static const double placeholderLargeIconSize = 26;

  /// 大きい枠の文字（「メニュー画像」）の大きさ（500）。
  static const double placeholderLargeLabelFontSize = 12;

  /// 枠の中の、アイコンと文字の間隔。
  static const double placeholderGap = 6;

  /// 枠の中の余白（狭い枠で、文字が縁に付かないように）。
  static const double placeholderPadding = 4;

  // 欄の見出しと、行を並べたカード（docs/design/AdminSchedule.dc.html の
  // h2 `margin:0 4px;font-size:13px;font-weight:700;color:sub`、欄の間は `gap:24px`、
  // 見出しとカードの間は `gap:8px`、行は `min-height:56px;padding:8px 16px`、
  // 行の間の線は `height:1px;margin-left:16px`）

  /// 欄の見出しの文字の大きさ（700）。
  static const double groupLabelFontSize = 13;

  /// 欄の見出しの左右の余白。
  static const double groupLabelHorizontalPadding = 4;

  /// 欄の見出しとカードの間隔。
  static const double groupGap = 8;

  /// 欄と欄の間隔。
  static const double groupSpacing = 24;

  /// カードの中の行の最小の高さ。
  static const double listRowMinHeight = 56;

  /// カードの中の行の余白。
  static const EdgeInsets listRowPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 8,
  );

  /// カードの中の行の名前の文字の大きさ。
  static const double listRowFontSize = 15;

  /// カードの中の行の間の線の、左の字下げ。
  static const double listDividerIndent = 16;

  // 営業時間・予約枠（docs/design/AdminSchedule.dc.html）

  /// 画面の本文の余白（`padding:8px 16px 32px`）。
  static const EdgeInsets schedulePagePadding = EdgeInsets.fromLTRB(
    16,
    8,
    16,
    32,
  );

  /// 曜日の行の、部品の間隔（`gap:10px`）。
  static const double scheduleRowGap = 10;

  /// 曜日の名前の幅（`width:44px;font-size:15px;font-weight:700`）。
  static const double scheduleWeekdayWidth = 44;

  /// 営業時間の枠の角丸（`border-radius:10px`）。
  static const double scheduleTimeRadius = 10;

  /// 営業時間の枠の左右の余白（`padding:0 12px`）。「定休日」の文字の左右にも使う。
  static const double scheduleTimeHorizontalPadding = 12;

  /// 営業時間の枠の、時刻と「〜」の間隔（デザイン案の「10:00 〜 20:00」の空白の幅）。
  static const double scheduleTimeSeparatorGap = 4;

  /// 営業時間の枠と「定休日」の文字の大きさ（`font-size:14px`）。
  static const double scheduleTimeFontSize = 14;

  /// 時刻を選ぶ一覧（開いたとき）の最大の高さ。デザイン案にはないので、
  /// 390×844 の画面で上下に余白が残る高さにする。
  static const double scheduleTimeMenuMaxHeight = 320;

  /// 同時に受け付ける人数の行の最小の高さ（`min-height:60px`）。
  static const double scheduleCapacityRowMinHeight = 60;

  /// 人数を増やす・減らすボタンの角丸（44×44・`border-radius:12px`）。
  static const double stepperButtonRadius = 12;

  /// 人数を増やす・減らすボタンの記号（−・＋）の大きさ（`font-size:20px`）。
  static const double stepperButtonIconSize = 20;

  /// 人数の値の幅（`width:40px`）。
  static const double stepperValueWidth = 40;

  /// 人数の値の文字の大きさ（`font-size:17px;font-weight:700`）。
  static const double stepperValueFontSize = 17;

  /// 人数のボタンと値の間隔（`gap:4px`）。
  static const double stepperGap = 4;

  /// 休業日の行の余白（`padding:10px 8px 10px 16px`）。
  static const EdgeInsets closedDayRowPadding = EdgeInsets.fromLTRB(
    16,
    10,
    8,
    10,
  );

  /// 休業日の行の、日付と削除のボタンの間隔（`gap:12px`）。
  static const double closedDayRowGap = 12;

  /// 休業日の行の削除のアイコンの大きさ。
  static const double closedDayRemoveIconSize = 20;
}
