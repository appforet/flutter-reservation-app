import 'package:flutter/painting.dart';

/// 部品の寸法と文字の大きさ。デザイン案（`docs/2-basic-design/design/`）の inline style の値を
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

  /// 主ボタン（`AppPrimaryButton`）と枠線のボタン（`AppOutlinedButton`）の内側の余白。
  static const EdgeInsets buttonPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 12,
  );

  /// 画面の下に置く保存のボタン（`SaveButton`）の外側の余白。
  static const EdgeInsets saveButtonPadding = EdgeInsets.fromLTRB(
    16,
    12,
    16,
    16,
  );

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

  /// 入力欄の上下の余白。
  static const double inputVerticalPadding = 14;

  /// 入力欄のフォーカス時の枠線の太さ（エラーのときも同じ）。
  static const double inputFocusedBorderWidth = 1.5;

  /// 入力欄の文字の大きさ。
  static const double inputFontSize = 16;

  /// 入力欄の名前（ラベル）の文字の大きさ（700）。
  static const double fieldLabelFontSize = 14;

  /// ラベル・入力欄・補足の文の間隔。
  static const double fieldGap = 6;

  /// 入力欄の名前と「必須」の印の横の間隔。
  static const double fieldLabelMarkGap = 8;

  /// 入力欄の名前が長く、「必須」の印が次の行に回るときの行の間隔。
  static const double fieldLabelRunGap = 4;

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

  /// カード（`AppCard`）の内側の余白の既定。
  static const EdgeInsets cardPadding = EdgeInsets.all(16);

  // 区切りの線（`height:1px;background:line`）

  /// 区切りの線（`Divider`）の太さと高さ（線の上下の余白なし）。一覧やカードの行の間と、
  /// ログインの「または」「デモ」の左右の線で使う。
  static const double dividerThickness = 1;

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

  /// セクションの見出しと右のリンクの間隔。
  static const double sectionHeaderGap = 8;

  /// セクションの見出しの右のリンクの、押せる範囲（押したときの色）の角丸。
  static const double sectionLinkRadius = 8;

  /// セクションの見出しの右のリンクの、文字と矢印の間隔。
  static const double sectionLinkIconGap = 2;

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

  /// ステップ表示の丸の中の数字の行の高さ（文字の大きさと同じ）。
  static const double stepNumberLineHeight = 1;

  /// ステップ表示の済んだ手順のチェックの大きさ。
  static const double stepCheckIconSize = 16;

  /// ステップ表示の済んだ手順のチェックの線の太さ（`stroke-width="2.4"`）。
  static const double stepCheckStrokeWidth = 2.4;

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

  /// 画面の本文の余白。この値の画面は、どれもこの 1 つを使う。下の余白は、画面ごとに
  /// 足すか置き換える（MediaQuery の下の余白を足す、下の欄との間隔に置き換えるなど）。
  /// ホームは、左右の余白を部分ごとに付けるので、上と下の値だけを使う。
  /// ようこそ・予約完了・お店の下の余白は値が違うので、別の定数
  /// （`WelcomeSizes.bodyPadding` など）にある。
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

  // メニュー管理（docs/2-basic-design/design/AdminMenu.dc.html）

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

  // メニュー登録（docs/2-basic-design/design/AdminMenuEdit.dc.html）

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

  // 欄の見出しと、行を並べたカード（docs/2-basic-design/design/AdminSchedule.dc.html の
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

  // 営業時間・予約枠（docs/2-basic-design/design/AdminSchedule.dc.html）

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

  /// 予約枠の間隔の行の、名前と補足の間隔（`gap:2px`）。
  static const double scheduleIntervalLabelGap = 2;

  /// 予約枠の間隔の行の補足（「時間割の1マスの長さ」）の文字の大きさ（`font-size:12px`、sub）。
  static const double scheduleIntervalHintFontSize = 12;

  /// 予約枠の間隔の切り替えの外枠の余白（`padding:3px`。bg の地、line の枠線）。
  static const double scheduleIntervalTogglePadding = 3;

  /// 予約枠の間隔の切り替えの外枠の角丸（`border-radius:12px`）。
  static const double scheduleIntervalToggleRadius = 12;

  /// 予約枠の間隔の切り替えのボタンの角丸（`border-radius:9px`）。
  static const double scheduleIntervalSegmentRadius = 9;

  /// 予約枠の間隔の切り替えのボタンの最小の幅（`min-width:58px`）。高さは、デザイン案の
  /// 40 ではなく [tapTarget]（44）にする（#112 要件 7）。
  static const double scheduleIntervalSegmentMinWidth = 58;

  /// 予約枠の間隔の切り替えのボタンの、文字の左右の余白（文字を大きくしたとき）。
  static const double scheduleIntervalSegmentHorizontalPadding = 8;

  /// 予約の決まりの行の最小の高さ（`min-height:56px`）。
  static const double scheduleRuleRowMinHeight = 56;

  /// 予約の決まりの行の余白（`padding:0 16px`。文字を大きくしたときも上下に空ける）。
  static const EdgeInsets scheduleRuleRowPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 8,
  );

  /// 予約の決まりの行の、アイコン・名前・値・矢印の間隔（`gap:14px`）。
  static const double scheduleRuleRowGap = 14;

  /// 予約の決まりの行のアイコンの大きさ（`svg width="22"`、pd）。
  static const double scheduleRuleIconSize = 22;

  /// 予約の決まりの行の今の値の文字の大きさ（`font-size:13px`、sub）。
  static const double scheduleRuleValueFontSize = 13;

  /// 予約の決まりの行の右向きの矢印の大きさ（`svg width="18"`、sub）。
  static const double scheduleRuleChevronSize = 18;

  /// 予約の決まりの行の、保存中の進行表示の大きさ（矢印の場所に出す）。
  static const double scheduleRuleProgressSize = 18;

  /// 予約の決まりの行の、保存中の進行表示の線の太さ。
  static const double scheduleRuleProgressStrokeWidth = 2;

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

  // 予約の流れの画面（docs/2-basic-design/design/BookMenu・BookDate・BookConfirm・BookDone）

  /// 予約の流れの本文の見出しの文字の大きさ（h2 `font-size:20px`、Zen Maru Gothic 700）。
  static const double bookingHeadingFontSize = 20;

  /// 予約の流れの下のボタンの欄の余白（`padding:14px 16px 30px`）。下の余白は、
  /// 端末の下の安全な領域・下のタブのぶんとして画面が足す。
  static const EdgeInsets bookingActionBarPadding = EdgeInsets.fromLTRB(
    16,
    14,
    16,
    14,
  );

  /// 予約の流れの下のボタンの欄の、項目とボタンの間隔（`gap:10px`）。
  static const double bookingActionBarGap = 10;

  /// 下のボタンの欄の項目（「選択中」など）の文字の大きさ（`font-size:14px`）。
  static const double bookingActionBarFontSize = 14;

  /// 下のボタンの欄の、選んでいる日時の文字の大きさ（`font-size:16px`、700）。
  static const double bookingActionBarValueFontSize = 16;

  /// メニュー選択の本文の部品の間隔（`gap:16px`）。
  static const double bookingMenuGap = 16;

  // メニュー選択のカード（`padding:14px;gap:14px;border-radius:16px`、
  // 選んでいるときは `border:2px solid primary;background:soft`）

  /// メニュー選択のカードの間隔（`gap:10px`）。
  static const double menuOptionGap = 10;

  /// メニュー選択のカードの余白。
  static const double menuOptionPadding = 14;

  /// メニュー選択のカードの、画像・文字・選択の印の間隔。
  static const double menuOptionContentGap = 14;

  /// 選んでいるメニューのカードの枠線の太さ。
  static const double menuOptionSelectedBorderWidth = 2;

  /// メニュー選択のカードの画像の大きさ（`72×72`、角丸 12）。
  static const double menuOptionImageSize = 72;

  /// メニュー選択のカードの画像の角丸。
  static const double menuOptionImageRadius = 12;

  /// メニュー選択のカードのメニュー名の文字の大きさ（700）。
  static const double menuOptionNameFontSize = 16;

  /// メニュー選択のカードの所要時間・料金の文字の大きさ（700、pd）。
  static const double menuOptionSummaryFontSize = 14;

  /// メニュー選択のカードの、名前と所要時間・料金の間隔（`gap:5px`）。
  static const double menuOptionTextGap = 5;

  /// 選択の印（丸）の大きさ（`24×24`、枠線 2）。
  static const double radioSize = 24;

  /// 選択の印の枠線の太さ。
  static const double radioBorderWidth = 2;

  /// 選択の印の中の点の大きさ（`12×12`）。
  static const double radioDotSize = 12;

  // 日時選択（docs/2-basic-design/design/BookDate.dc.html）

  /// 日時選択の本文の部品の間隔（`gap:14px`）。
  static const double bookingDateGap = 14;

  /// 選んだメニューの欄の余白（`padding:10px 14px;border-radius:12px`）。
  static const EdgeInsets selectedMenuPadding = EdgeInsets.symmetric(
    horizontal: 14,
    vertical: 10,
  );

  /// 選んだメニューの欄の角丸。
  static const double selectedMenuRadius = 12;

  /// 選んだメニューの欄の、アイコン・名前・「変更」の間隔（`gap:10px`）。
  static const double selectedMenuGap = 10;

  /// 選んだメニューの欄のメニュー名の文字の大きさ（700）。
  static const double selectedMenuFontSize = 14;

  /// 選んだメニューの欄の「変更」の文字の大きさ（700、pd）。
  static const double selectedMenuLinkFontSize = 13;

  /// 小さなアイコン（メニュー・日時・料金などの印）の大きさ（`20×20`）。
  static const double smallIconSize = 20;

  /// 前の週・次の週のボタンの角丸（44×44、`border:1px solid line`）。
  static const double weekButtonRadius = 12;

  /// 表の 7 日の範囲の文字の大きさ（Zen Maru Gothic 700）。
  static const double weekRangeFontSize = 16;

  /// 凡例の文字の大きさ（`font-size:12px`）。
  static const double legendFontSize = 12;

  /// 凡例の項目の間隔（`gap:16px`）。
  static const double legendGap = 16;

  /// 凡例の項目が次の行に回るときの、行の間隔。
  static const double legendRunGap = 4;

  /// 凡例の 1 つの項目の、印と名前の間隔。
  static const double legendItemGap = 4;

  /// 当日予約の案内の文と、電話番号のリンクの間隔。
  static const double sameDayNoticeGap = 4;

  /// 当日予約の案内の電話番号のリンクの、上下の余白（押せる範囲を広げる）。
  static const double phoneLinkVerticalPadding = 4;

  /// 凡例の ◎ の大きさ。
  static const double legendAvailableMarkFontSize = 16;

  /// 凡例の電話の印（デザイン案 BookDate の凡例の `width:15px`）。
  static const double legendCallIconSize = 15;

  /// 凡例の × の大きさ。
  static const double legendUnavailableMarkFontSize = 15;

  /// 凡例の「休」の大きさ（700）。
  static const double legendClosedMarkFontSize = 13;

  /// 週の表の余白（`padding:6px 4px 4px`）。角丸は [cardRadius]。
  static const EdgeInsets weekTablePadding = EdgeInsets.fromLTRB(4, 6, 4, 4);

  /// 週の表の枠線の太さ（`border:1px solid line`。`Border.all` の既定の太さと同じ）。
  /// 中を切り抜く角丸は、[cardRadius] からこの太さを引く。
  static const double weekTableBorderWidth = 1;

  /// 週の表の時刻の列の幅（`grid-template-columns:44px …`）。
  static const double weekTableTimeColumnWidth = 44;

  /// 文字を大きくしたときの、週の表の時刻の列の幅の、時刻の文字の大きさに対する倍率
  /// （「10:00」が収まる幅）。
  static const double weekTableTimeColumnWidthFactor = 3.6;

  /// 週の表の見出しの行の、日付の欄の高さ（`height:48px;border-radius:10px`）。
  static const double weekTableHeaderHeight = 48;

  /// 週の表の見出しの行の下の余白（`padding-bottom:4px`）。
  static const double weekTableHeaderBottomPadding = 4;

  /// 週の表の見出しの行の、文字の行の高さ（文字の大きさに対する倍率）。文字を大きく
  /// したときの見出しの行の高さも、これで決める。
  static const double weekTableHeaderLineHeight = 1.2;

  /// 週の表の見出しの曜日の文字の大きさ（700）。
  static const double weekTableWeekdayFontSize = 13;

  /// 週の表の見出しの日付（「11/23」）と、「時間」の文字の大きさ。
  static const double weekTableDateFontSize = 10;

  /// 週の表の時刻の文字の大きさ。
  static const double weekTableTimeFontSize = 11;

  /// 週の表の行の高さ（`height:44px`）。
  static const double weekTableRowHeight = 44;

  /// 週の表のます目の余白（`padding:2px`）。
  static const double weekTableCellPadding = 2;

  /// 週の表の、見出しの日付の欄と ◎ のボタンの角丸（`border-radius:10px`）。
  static const double weekTableCellRadius = 10;

  /// 週の表の ◎ の大きさ（`font-size:18px`）。
  static const double weekTableAvailableMarkFontSize = 18;

  /// 文字を大きくしたときの、週の表の行の高さを決める、◎ の行の高さ（文字の大きさに
  /// 対する倍率）。
  static const double weekTableAvailableMarkLineHeight = 1.5;

  /// 日時選択の表の電話の印（当日予約を受け付けないときの今日の空き。デザイン案
  /// BookDate の `width:18px`）。
  static const double weekTableCallIconSize = 18;

  /// 週の表の × の大きさ（`font-size:16px`）。
  static const double weekTableUnavailableMarkFontSize = 16;

  /// 週の表の「休」「−」の大きさ（`font-size:12px`、700）。
  static const double weekTableClosedMarkFontSize = 12;

  /// 週の表の 30 分の行の上の点線の、線と間の長さ。
  static const double weekTableDashLength = 3;

  // 「アイコン・名前・値」の行（予約の内容・予約詳細・お店の情報。`padding:4px 16px` の
  // 枠の中に、`padding:12px 0;gap:12px` の行を並べる）

  /// 行を入れる枠の余白。
  static const EdgeInsets infoCardPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 4,
  );

  /// 1 行の上下の余白（`padding:12px 0`）。
  static const EdgeInsets infoRowPadding = EdgeInsets.symmetric(vertical: 12);

  /// アイコンと、名前・値の間隔（`gap:12px`）。
  static const double infoRowGap = 12;

  /// 名前と値の間隔（`gap:2px`）。
  static const double infoLabelGap = 2;

  /// アイコンの大きさ（`svg width="20"`）。
  static const double infoIconSize = 20;

  /// 名前の文字の大きさ（`font-size:12px`、sub）。
  static const double infoLabelFontSize = 12;

  /// 値の文字の大きさ（`font-size:15px;line-height:1.6`）。
  static const double infoValueFontSize = 15;

  /// 値の行の高さ（文字の大きさに対する倍率）。
  static const double infoValueLineHeight = 1.6;

  /// 内容の確認の本文の部品の間隔（`gap:18px`）。
  static const double bookingConfirmGap = 18;

  /// 内容の確認の、予約の内容のカードとキャンセル受付期限の 1 行の間隔（#112 要件 17。
  /// デザイン案の「ご予約前の注意」の一覧は出さず、その文字の大きさに合わせる）。
  static const double bookingConfirmNoteGap = 12;

  /// 内容の確認のキャンセル受付期限の 1 行の文字の大きさ（`font-size:13px`、sub）。
  static const double bookingConfirmNoteFontSize = 13;

  /// 内容の確認のキャンセル受付期限の 1 行の行の高さ。
  static const double bookingConfirmNoteLineHeight = 1.6;

  // 予約完了（docs/2-basic-design/design/BookDone.dc.html）

  /// 予約完了の本文の余白（`padding:110px 24px 40px`。上は、上部の安全な領域の
  /// ぶん（デザイン案の上部のバーの `padding-top:52px`）を引いた値）。
  static const EdgeInsets bookingDonePadding = EdgeInsets.fromLTRB(
    24,
    58,
    24,
    40,
  );

  /// 予約完了の本文の部品の間隔（`gap:18px`）。
  static const double bookingDoneGap = 18;

  /// 予約完了の印の外の丸（soft）の大きさ。
  static const double bookingDoneOuterCircleSize = 96;

  /// 予約完了の印の内の丸（primary）の大きさ。
  static const double bookingDoneInnerCircleSize = 68;

  /// 予約完了の印のチェックの大きさ。
  static const double bookingDoneCheckIconSize = 38;

  /// 予約完了の印のチェックの線の太さ（`stroke-width="2.6"`）。
  static const double bookingDoneCheckStrokeWidth = 2.6;

  /// 予約完了の見出しの文字の大きさ（h1 `font-size:24px`、Zen Maru Gothic 700）。
  static const double bookingDoneTitleFontSize = 24;

  /// 予約完了の見出しの下の文の文字の大きさ（`font-size:14px;line-height:1.8`、sub）。
  static const double bookingDoneMessageFontSize = 14;

  /// 予約完了の見出しの下の文の行の高さ。
  static const double bookingDoneMessageLineHeight = 1.8;

  // ダイアログ（docs/2-basic-design/design/DialogsUser.dc.html・DialogsAdmin.dc.html の
  // `width:300px;padding:24px 20px 18px;border-radius:20px;gap:14px`）

  /// ダイアログの幅。
  static const double dialogWidth = 300;

  /// ダイアログの外の空き（デザイン案の 360 の枠に 300 のダイアログで、左右 30）。
  /// 狭い画面でも幅 300 を保てるよう、Material の既定（左右 40）より狭くする。
  static const EdgeInsets dialogInsetPadding = EdgeInsets.symmetric(
    horizontal: 30,
    vertical: 24,
  );

  /// ダイアログの角丸。
  static const double dialogRadius = 20;

  /// ダイアログの余白。
  static const EdgeInsets dialogPadding = EdgeInsets.fromLTRB(20, 24, 20, 18);

  /// ダイアログの中の、アイコン・題名・本文・内容の箱・ボタンの間隔。
  static const double dialogGap = 14;

  /// ダイアログの影のぼかし（`box-shadow:0 18px 48px`）。
  static const double dialogShadowBlur = 48;

  /// ダイアログの影の下へのずれ。
  static const double dialogShadowOffsetY = 18;

  /// ダイアログのアイコンの丸の大きさ（`56×56`）。
  static const double dialogIconCircleSize = 56;

  /// ダイアログのアイコンの大きさ（`svg width="28"`）。
  static const double dialogIconSize = 28;

  /// ダイアログの題名の文字の大きさ（h3 `font-size:18px;line-height:1.5`、
  /// Zen Maru Gothic 700）。
  static const double dialogTitleFontSize = 18;

  /// ダイアログの題名の行の高さ。
  static const double dialogTitleLineHeight = 1.5;

  /// ダイアログの本文の文字の大きさ（`font-size:14px;line-height:1.75`、sub）。
  static const double dialogMessageFontSize = 14;

  /// ダイアログの本文の行の高さ。
  static const double dialogMessageLineHeight = 1.75;

  /// ダイアログの内容の箱の下の一言（`font-size:12px;line-height:1.6`、sub。
  /// 当日の電話のダイアログ）。
  static const double dialogNoteFontSize = 12;

  /// ダイアログの内容の箱の下の一言の行の高さ。
  static const double dialogNoteLineHeight = 1.6;

  /// ダイアログの内容の箱の余白（`padding:12px 14px;border-radius:12px`、bg の地）。
  static const EdgeInsets dialogDetailsPadding = EdgeInsets.symmetric(
    horizontal: 14,
    vertical: 12,
  );

  /// ダイアログの内容の箱の角丸。
  static const double dialogDetailsRadius = 12;

  /// ダイアログの内容の箱の行の間隔（`gap:6px`）。
  static const double dialogDetailsRowGap = 6;

  /// ダイアログの内容の箱の、項目名と値の間隔（`gap:10px`）。
  static const double dialogDetailsColumnGap = 10;

  /// ダイアログの内容の箱の文字の大きさ（`font-size:13px`。値は 700）。
  static const double dialogDetailsFontSize = 13;

  /// ダイアログのボタンの間隔（`gap:8px`）。
  static const double dialogButtonGap = 8;

  /// ダイアログのボタンの上の、ほかの間隔に足す空き（`margin-top:4px`）。
  static const double dialogButtonsTopMargin = 4;

  // 選択肢のボトムシート（docs/2-basic-design/design/SheetsToasts.dc.html の S-01。
  // `padding:10px 16px 28px;border-radius:24px 24px 0 0;gap:12px`、
  // つまみ 40×5・角丸 3、
  // 題名 16px、選択肢の行 `min-height:56px;padding:0 6px;gap:14px;font-size:16px` と
  // line の区切り、「キャンセル」`min-height:50px;border-radius:12px;font-size:15px`）

  /// ボトムシートの上の角丸。
  static const double sheetRadius = 24;

  /// ボトムシートの余白。
  static const EdgeInsets sheetPadding = EdgeInsets.fromLTRB(16, 10, 16, 28);

  /// ボトムシートの中の、つまみ・題名・選択肢・ボタンの間隔。
  static const double sheetGap = 12;

  /// つまみの幅。
  static const double sheetHandleWidth = 40;

  /// つまみの高さ。
  static const double sheetHandleHeight = 5;

  /// つまみの角丸。
  static const double sheetHandleRadius = 3;

  /// 題名の文字の大きさ（h3 `font-size:16px`、Zen Maru Gothic 700）。
  static const double sheetTitleFontSize = 16;

  /// 選択肢の行の最小の高さ。
  static const double sheetOptionMinHeight = 56;

  /// 選択肢の行の左右の余白。
  static const EdgeInsets sheetOptionPadding = EdgeInsets.symmetric(
    horizontal: 6,
  );

  /// 選択肢の行の、文字とチェックの印の間隔。
  static const double sheetOptionGap = 14;

  /// 選択肢の行の文字の大きさ。
  static const double sheetOptionFontSize = 16;

  /// 選んでいる行のチェックの印の大きさ（行のアイコンと同じ 22）。
  static const double sheetCheckIconSize = 22;

  /// 「キャンセル」の最小の高さ。
  static const double sheetCancelHeight = 50;

  /// 「キャンセル」の角丸。
  static const double sheetCancelRadius = 12;

  /// 「キャンセル」の文字の大きさ（700）。
  static const double sheetCancelFontSize = 15;

  // トースト（画面下部の通知。docs/2-basic-design/design/SheetsToasts.dc.html の
  // `min-height:52px;padding:8px 10px 8px 16px;border-radius:14px;gap:10px`）

  /// トーストの最小の高さ。
  static const double toastMinHeight = 52;

  /// トーストの余白。
  static const EdgeInsets toastPadding = EdgeInsets.fromLTRB(16, 8, 10, 8);

  /// トーストの角丸。
  static const double toastRadius = 14;

  /// トーストのアイコンと文字の間隔。
  static const double toastGap = 10;

  /// トーストのアイコンの大きさ（`svg width="20"`）。
  static const double toastIconSize = 20;

  /// トーストのアイコンの線の太さ（`stroke-width="2.2"`）。
  static const double toastIconStrokeWidth = 2.2;

  /// トーストの文字の大きさ（`font-size:14px;font-weight:500;line-height:1.5`）。
  static const double toastFontSize = 14;

  /// トーストの文字の行の高さ。
  static const double toastLineHeight = 1.5;

  /// トーストを出している時間（デザイン案の「約 3 秒」）。
  static const Duration toastDuration = Duration(seconds: 3);

  // 下のタブ（docs/2-basic-design/design/Home.dc.html などの `nav`。`padding:6px 8px 26px`、
  // 各タブは `padding:8px 0;gap:4px`、印は 56×30・角丸 15、アイコンは 22、
  // 名前は `font-size:11px`（選んでいるタブは 700、ほかは 500））

  /// 下のタブの上と左右の余白。
  static const EdgeInsets tabBarPadding = EdgeInsets.fromLTRB(8, 6, 8, 0);

  /// 下のタブの下の余白の最小の値。デザイン案の下の 26 は、端末の下の安全な領域
  /// （ホームインジケータ）の代わりに描いたものなので、端末の安全な領域があれば
  /// それを使い、ない端末（Web・ホームボタンのある端末など）では、左右と同じ 8 にする。
  static const double tabBarMinBottomPadding = 8;

  /// 下のタブの 1 つ分の上下の余白。
  static const double tabItemVerticalPadding = 8;

  /// 下のタブの印とタブの名前の間隔。
  static const double tabItemGap = 4;

  /// 下のタブの印（選んでいるタブの soft の丸い地）の大きさ。
  static const Size tabIndicatorSize = Size(56, 30);

  /// 下のタブのアイコンの大きさ。
  static const double tabIconSize = 22;

  /// 下のタブの選んでいるタブのアイコンの線の太さ（`stroke-width="2"`）。
  static const double tabSelectedIconStrokeWidth = 2;

  /// 下のタブの名前の文字の大きさ。
  static const double tabLabelFontSize = 11;

  /// 下のタブの名前の行の高さ。
  static const double tabLabelLineHeight = 1.3;

  /// 下のタブのキーボードのフォーカスの枠の太さ。
  static const double tabFocusRingWidth = 2;

  // 一覧や空き枠の部分の、読み込み中・読み込みの失敗（`async_section.dart`）と、
  // ログイン状態の確かめの失敗（`lib/app.dart`）

  /// 一覧や空き枠の部分の、読み込み中・読み込みの失敗の表示の余白。
  static const EdgeInsets asyncSectionPadding = EdgeInsets.all(24);

  /// 「読み込めませんでした」の文と「再試行」の間隔。
  static const double loadFailedGap = 16;

  // デモ用スタッフの案内の帯（`DemoStaffNoticeFrame`。デザイン案にない部品。
  // 文字は `bodySmall` を土台にして、行の高さだけを足す）

  /// デモ用スタッフの案内の帯の余白。
  static const EdgeInsets demoStaffNoticePadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 10,
  );

  /// デモ用スタッフの案内の帯の、アイコンと文の間隔。
  static const double demoStaffNoticeGap = 8;

  /// デモ用スタッフの案内の帯のアイコンの大きさ。
  static const double demoStaffNoticeIconSize = 18;

  /// デモ用スタッフの案内の帯の文の行の高さ。
  static const double demoStaffNoticeLineHeight = 1.5;
}
