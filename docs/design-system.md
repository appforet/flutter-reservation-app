# デザインシステム

アプリの見た目の決まり（色・文字・余白・部品・言葉づかい）をまとめた文書です。新しい画面を作るとき、デザイン案を足すとき、画面をレビューするときに読みます。

- **この文書が、見た目の決まりの正本です。** 値そのものは `lib/core/theme/` の定数にあり、この文書はその使い方を書きます。
- 値の出どころは、デザイン案（`docs/design/`）の配色「森グリーン」と inline style です。デザイン案をアプリに当てはめたのは、仕様書 [#87](https://github.com/appforet/flutter-reservation-app/issues/87)（技術的な決定 1・2）です。
- Claude の Artifact の「Design System」にも、同じ内容の写しを作っています。Claude Design で新しい画面を作るとき、この写しを使うと同じ色・フォントで作れます。Artifact はアカウントに属するので、正本にはしません（[下の「変えるときの順番」](#変えるときの順番)）。

この文書の決まりは「今の決まり」です。最後の節の「[今のずれと提案](#今のずれと提案)」は、まだ決まっていない提案で、決まりではありません。

## 基本の考え方

- **デザイン案の値を、名前を付けた定数にして使います。** 画面には直接の色の値（`Color(0x…)`）や寸法の数字を書かず、`AppColors`・`AppSizes`・画面ごとの `*Sizes` の定数を使います。
- **共通の段（scale）はありません。** 余白の 4・8・16、角の sm・md・lg のような名前付きの段はなく、部品ごとの定数（`cardRadius`・`sectionGap` など）があるだけです。新しい部品は、下の表の値に合わせます。
- **高さは最小の値です。** 文字を大きくすると部品は伸び、文字がはみ出したり切れたりしないようにします。
- **配色は「森グリーン」の 1 つだけです。** ダークモードと配色の切り替えは作りません（[docs/prd.md](prd.md) の「作らないもの」）。
- **画面はスマートフォンの幅を基準にします。** 幅 390 で確かめ、Web の広い画面では中央に寄せて 480 までにします。

## 色

定数は `AppColors`（`lib/core/theme/app_colors.dart`）の 20 個です。名前はデザイン案の名前のままです。内訳は、配色「森グリーン」の 12 色（`bg`〜`onp` のうち `accentText` を除くもの）、あとから足したデザイン案の `danger`・`dangerSoft`、アプリで足した `accentText`、デザイン案に直接の値で書かれていた 5 色（`toastIcon`〜`sunday`）です。

| 定数 | 値 | 使うところ |
| --- | --- | --- |
| `bg` | `#F5F7F2` | 画面の地。中立のバッジと、ダイアログの内容の箱の地 |
| `surface` | `#FFFFFF` | カード・入力欄・下のタブ・ダイアログ・ボトムシートの地 |
| `ink` | `#1F2A24` | 本文の文字。成功とお知らせのトーストの地 |
| `sub` | `#56635B` | 補足の文字・アイコン、入力欄の案内、選んでいないタブの文字 |
| `primary` | `#3D7A5A` | 主ボタンの地、今の手順、選んだ予約枠、入力欄のフォーカスの枠 |
| `pd` | `#2C5C43` | リンク、選んでいるタブの文字、料金、`soft` の地の上の文字 |
| `soft` | `#E4EFE7` | 「予約確定」のバッジ、選んでいるタブの印、写真の代わりの枠、マイページの「ご予約中」 |
| `line` | `#DCE3DD` | 区切りの線と、カード・入力欄・中立のボタンの枠線 |
| `accent` | `#B4472E` | 入力欄のエラーと注意（文字・アイコン・枠線。営業時間の誤りの枠線も）。ログアウト・予約のキャンセル（お客さん）・メニューの削除の文字やアイコン、ロゴの実。`accentSoft` の地の上で `accent` を使うのはアイコンだけです（予約詳細のキャンセル期限の案内のアイコン、破棄のダイアログ（D-09）のアイコン）。文字は `accentText` です（デモ用スタッフの帯は、アイコンも `accentText`） |
| `accentSoft` | `#F6E4DE` | `accent` の薄い地。「必須」の印、予約詳細のキャンセル期限の案内、破棄のダイアログ（D-09）の丸、デモ用スタッフの帯 |
| `accentText` | `#A8422B` | `accentSoft` の地の上の文字（デモ用スタッフの帯の文字とアイコンも） |
| `berry` | `#EE8E72` | 今は使っていません（デザイン案の配色にある色。ロゴの実は `accent` で描いています） |
| `onp` | `#FFFFFF` | `primary` と `danger` の地の上の文字・アイコン |
| `danger` | `#B23A2E` | 危険なダイアログの主ボタンの地と上のアイコン、注意のダイアログ（予約の重複 D-05）の上のアイコン、失敗のトーストの地、スタッフの予約一覧のキャンセルのボタンの文字 |
| `dangerSoft` | `#F8E3E0` | 危険な操作と、注意の知らせ（予約の重複 D-05）のダイアログのアイコンの丸 |
| `toastIcon` | `#9FD8B4` | `ink` の地のトーストのアイコン |
| `scrim` | `#19201C`（不透明度 55%） | ダイアログとボトムシートの後ろの幕 |
| `dialogShadow` | `#000000`（不透明度 25%） | ダイアログの影 |
| `saturday` | `#2F5D9A` | 日時選択の表と、スタッフの予約一覧の日付の、土曜 |
| `sunday` | `#B03A2E` | 日時選択の表と、スタッフの予約一覧の日付の、日曜・祝日 |

使い方の決まり:

- 本文は `ink`、補足は `sub` にします。主に `bg` か `surface` の上に置きます（受け付けていない予約枠の「-」は、`line` の上の `sub` です）。
- 主な操作は `primary` の地に `onp` の文字にします。
- `soft` の地の上で色を付ける文字は `pd` にします（「予約確定」のバッジ）。色を付けない文字は `ink` のままです（予約詳細の日付、マイページの「ご予約中」のカード）。
- `accentSoft` の地の上で差し色の文字を使うときは、`accent` ではなく `accentText` にします（色を付けない文字は `ink` のままです。予約詳細のキャンセル期限の案内）。`accent` だとコントラストが 4.40:1 で、4.5:1 に届かないためです。`accentText` はデザイン案になく、アプリで足した色です。
- `danger` と `dangerSoft` は、取り返しのつかない操作の確かめと、失敗・注意の知らせに使います。使う所は、危険なダイアログ（予約のキャンセル・メニューの削除・予約にかかる設定の変更 A-04 の確かめ）の主ボタンの地と上のアイコン（丸の地は `dangerSoft`。スタッフが予約をキャンセルするときのダイアログには、アイコンがありません）、注意のダイアログ（予約の重複 D-05）の上のアイコン（丸の地は `dangerSoft`）、失敗のトーストの地、スタッフの予約一覧のキャンセルのボタンの文字です。画面の中のキャンセル・削除の文字のボタン（お客さんの予約詳細の「予約をキャンセルする」、メニューの編集の削除）は `accent` です（[下の「今のずれと提案」](#今のずれと提案)）。入力欄のエラーは `accent`（Material の `ColorScheme.error`）のままにします。
- `saturday` と `sunday` は、日付の曜日の色だけに使います。
- 文字と地の組み合わせは、コントラスト比 4.5:1 以上にします。主な組み合わせ（12 組）は `test/core/theme/app_theme_test.dart` が確かめています。
- カードは影を付けず、`line` の 1px の枠線で区切ります。

## 文字

フォントは `AppFonts`（`lib/core/theme/app_fonts.dart`）です。

- 見出しは **Zen Maru Gothic** の 700、本文は **Noto Sans JP**（400・500・700）です。見出しのフォントにない文字（～ など）は Noto Sans JP で出します（`AppFonts.headingFallback`）。
- フォントは使う文字だけに絞ってアプリに同梱し、実行時に取りに行きません。絞る範囲は、ASCII・JIS X 0208 の全文字（かな・記号・第 1・第 2 水準の漢字）・CP932 の拡張文字（① ㈱ や、名前に使う 髙 﨑 など）・アプリの文言に使う文字です。ライセンス（SIL OFL）は `assets/fonts/` に同梱し、アプリのライセンスの一覧（`LicenseRegistry`）に登録しています。文言に新しい文字を足したときは、`python3 tool/fonts/subset_fonts.py` でフォントを作り直します。足りない文字があると `test/core/theme/app_fonts_test.dart` が失敗します。
- 文字の大きさは、部品ごとの定数（`AppSizes.buttonFontSize` など）を使います。Material の `textTheme` はほとんど使っていません。
- 字間（letter-spacing）は指定しません。

よく使う大きさ:

| 役目 | フォント | 大きさ・太さ | 定数の例 |
| --- | --- | --- | --- |
| 画面の大見出し（ログイン・アカウント登録など） | 見出し | 26・700 | `AppSizes.pageTitleFontSize` |
| 予約完了の見出し | 見出し | 24・700 | `AppSizes.bookingDoneTitleFontSize` |
| 予約の流れの見出し | 見出し | 20・700 | `AppSizes.bookingHeadingFontSize` |
| ダイアログの題名・セクションの見出し | 見出し | 18・700 | `AppSizes.dialogTitleFontSize`・`sectionTitleFontSize` |
| 上部のバーの題名 | 見出し | 17・700 | `AppSizes.topBarTitleFontSize` |
| ボタン | 本文 | 16・700（中立の枠線のボタンは 15・500） | `AppSizes.buttonFontSize`・`neutralButtonFontSize` |
| 入力欄 | 本文 | 16・400 | `AppSizes.inputFontSize` |
| 一覧の行 | 本文 | 15・400（営業時間・休みの日の行の見出しは 700） | `AppSizes.listRowFontSize` |
| 説明文・ダイアログの本文 | 本文 | 14（行の高さ 1.7・1.75） | `AppSizes.leadFontSize`・`dialogMessageFontSize` |
| 入力欄のラベル | 本文 | 14・700 | `AppSizes.fieldLabelFontSize` |
| 補足・バッジ | 本文 | 12（バッジは 700） | `AppSizes.helperFontSize`・`badgeFontSize` |
| 「必須」の印・タブの名前 | 本文 | 11 | `AppSizes.requiredMarkFontSize`・`tabLabelFontSize` |

文字の拡大の上限は、上部のバーの題名が 1.34 倍（`AppTopBar.maxTitleTextScale`）、下のタブの名前が 1.5 倍（`AppTabBar.maxLabelTextScale`）です。予約の流れのステップの数字は拡大しません（`AppReservationSteps`）。

## 余白・角・大きさ

寸法は `AppSizes`（`lib/core/theme/app_sizes.dart`）と、画面ごとのファイル（`home_sizes.dart`・`my_page_sizes.dart` など）にあります。いくつかの画面の部品で使う値は `AppSizes` に、1 つの画面（か 2 つの画面）にだけ出る値は画面ごとのファイルに置きます。

よく使う値:

| 役目 | 値 | 定数の例 |
| --- | --- | --- |
| 画面の本文の余白（左・上・右・下） | 16・8・16・32 | `AppSizes.pagePadding`（この値の画面は、この 1 つを使います。下の余白は、画面ごとに足すか置き換えます。ようこそ・予約完了・お店の下の余白は値が違うので、別の定数です） |
| セクションの間 | 24 | `HomeSizes.sectionGap` など |
| セクションの見出しと中身の間 | 12 | `HomeSizes.sectionContentGap` など |
| カードの中の余白 | 16 | `AppSizes.cardPadding`（`AppCard` の既定） |
| `AppPrimaryButton`・`AppOutlinedButton` の内側の余白（`SaveButton` はテーマの既定のまま） | 左右 16・上下 12 | `AppSizes.buttonPadding` |
| 画面の下の「保存する」のまわり（左・上・右・下） | 16・12・16・16 | `AppSizes.saveButtonPadding` |
| 入力欄の内側の余白 | 左右 14・上下 14 | `AppSizes.inputHorizontalPadding`・`inputVerticalPadding` |
| 読み込み中・読み込みの失敗の表示のまわり | 24 | `AppSizes.asyncSectionPadding` |
| 「読み込めませんでした」と「再試行」の間 | 16 | `AppSizes.loadFailedGap` |
| 「アイコン・名前・値」の行（予約の内容・予約詳細・お店の情報） | 枠の余白は左右 16・上下 4、行の上下 12、アイコンと文字の間 12、名前と値の間 2、アイコン 20、名前 12、値 15（行の高さ 1.6） | `AppSizes.info*`（`infoCardPadding`・`infoRowPadding` など 8 つ） |
| 入力欄と入力欄の間 | 18 | `AppSizes.formGap` |
| ラベル・欄・補足の間 | 6 | `AppSizes.fieldGap` |
| 縦に並べたボタンの間 | 10 | `AppSizes.buttonGap` |

角の丸み:

| 部品 | 値 | 定数 |
| --- | --- | --- |
| 「必須」の印 | 6 | `AppSizes.requiredMarkRadius` |
| バッジ・セクションの見出しのリンク（押したときの色） | 8 | `AppSizes.badgeRadius`・`sectionLinkRadius` |
| 入力欄・ダイアログの内容の箱・上部のバーのボタン | 12 | `AppSizes.inputRadius` など |
| ボタン・トースト | 14 | `AppSizes.buttonRadius`・`toastRadius` |
| カード | 16 | `AppSizes.cardRadius` |
| ダイアログ | 20 | `AppSizes.dialogRadius` |
| ボトムシート（上の角） | 24 | `AppSizes.sheetRadius` |

大きさ:

| 役目 | 値 | 定数 |
| --- | --- | --- |
| 押せる部分の最小 | 44×44 | `AppSizes.tapTarget` |
| 主ボタンの最小の高さ | 54 | `AppSizes.primaryButtonHeight` |
| 枠線のボタン・入力欄の最小の高さ | 52 | `AppSizes.outlinedButtonHeight`・`inputHeight` |
| 一覧の行の最小の高さ | 56 | `AppSizes.listRowMinHeight` |
| 上部のバー | 60 | `AppSizes.topBarHeight` |
| ダイアログの幅 | 300 | `AppSizes.dialogWidth` |
| Web の最大の幅 | 480 | `MobileWidthFrame` |

## 枠線・影

- 枠線は 1px（`line`）が基本です。primary の枠線のボタンと、入力欄のフォーカス時は 1.5px、選んだメニューとキーボードのフォーカスの枠は 2px です（`AppSizes.outlinedButtonBorderWidth`・`inputFocusedBorderWidth`・`menuOptionSelectedBorderWidth`・`tabFocusRingWidth`）。
- 区切りの線（`Divider`。一覧やカードの行の間と、ログインの「または」「デモ」の左右の線）は、太さ 1px（`line`）で、上下の余白を付けません。`Divider` に高さや太さを渡すときは、`AppSizes.dividerThickness` を使います（予約の内容のカードは高さだけを渡し、太さは Material の既定の 1 のままです）。
- アプリで決めている影は 2 つです。ダイアログ（`dialogShadow`、ぼかし 48、下に 18）と、ようこその画面のロゴの枠（`WelcomeSizes.logoBoxShadow`）です。
- そのほか、トースト（`SnackBar`）と営業時間の時刻のメニュー（`DropdownButton`）は、elevation を指定しておらず、Material の既定の影が付きます（デザイン案のトーストにも影があります）。
- カード・上部のバー・ダイアログの elevation は 0 です。ぼかしやガラスの表現は使いません。

## アイコン・ロゴ

- アイコンは `AppIcon`（`lib/core/widgets/app_icon.dart`）の 27 種類を使います。デザイン案の SVG（24 の枠、線の太さ 1.8、端は丸）を写したものです。
  - 形の一覧は `AppIconGlyph` です: `chevronLeft`・`chevronRight`・`check`・`list`・`image`・`calendar`・`yen`・`person`・`eye`・`eyeOff`・`trash`・`logout`・`bell`・`info`・`lock`・`home`・`shop`・`clock`・`phone`・`plus`・`minus`・`close`・`pencil`・`camera`・`mapPin`・`train`・`car`。
  - `camera`（メニューの編集の画像の欄）は、`docs/design/AdminMenuEdit.dc.html` の SVG を写したものです。
  - `minus`（予約枠の数の「減らす」）は、デザイン案にない形です。デザイン案のステッパーは文字の「−」「＋」ですが、アプリでは線のアイコン（`plus` の横の線と同じ `M5 12h14`）にして `plus` とそろえています。
  - `eyeOff` も、デザイン案に描かれていない状態のために、`eye` に斜めの線を足した形です。
- Material のアイコンで代わりにしません（`AppIcon` の説明に書いてある決まり）。`lib` で `Icons.*` は使っていません。部品がアイコンを受け取る所（`AppPrimaryButton`・`AppOutlinedButton` の `glyph` など）も、`AppIconGlyph` で受け取ります。日付の選択（`showDatePicker`）や `DropdownButton` など、Material の部品が中で描くアイコンはそのままです。
- ボタンの中のアイコン（`AppPrimaryButton`・`AppOutlinedButton`・予約枠の数のステッパー）は色を渡さず、ボタンの `IconTheme` の色を使います。押せないときは、ボタンの文字と同じ色になります。
- `AppIcon` の色は、渡さなければ `IconTheme` の色です（`IconButton` の中では、押せる・押せないに合わせて変わります）。`IconTheme` に色がないときは `ink` です。
- ロゴは、ななかまどの葉（`primary`）と実（`accent`）の絵です。`AppLogo`（`lib/core/widgets/app_logo.dart`）がコードで描き、ようこそとホームの上部で大きさを変えて使います。アプリのアイコンは `sh tool/app_icon/regenerate.sh` で作ります。

## 部品

画面は、`lib/core/widgets/` の共通の部品を組み合わせて作ります。

| 部品 | 種類 | デザイン案 |
| --- | --- | --- |
| `AppPrimaryButton` | 主ボタン（危険な操作では地を `danger` に） | 各画面の「確認画面へ」「ログイン」など |
| `AppOutlinedButton` | `primary`（「電話する」）・`neutral`（「戻る」など） | |
| `SaveButton` | 設定の画面の下の「保存する」 | AdminSchedule |
| `RetryButton` | 読み込みの失敗の「再試行」（テーマのままの枠線のボタン。幅は文字に合わせる）。`AsyncSection` の失敗の表示と、ログイン状態の確かめの失敗の画面で使う。欄の中の小さな再試行（スタッフのホームの数字・スタッフの予約一覧の空き枠）は `TextButton` のまま | |
| `AppCard` | `outlined`（枠線）・`soft`（「ご予約中」） | MyPage など |
| `AppStatusBadge` | `positive`（予約確定）・`neutral`（来店済み・キャンセル・非公開）・`attention` | MyPage など |
| `AppLabeledTextField` | 「必須」の印・補足・エラー・複数行・パスワード | SignUp・Login |
| `AppSectionHeader` | 見出しと右のリンク | Home |
| `AppTopBar` | 戻る・題名・右の部品・「管理者」の印 | 各画面の上部 |
| `AppTabBar` | 下のタブ。デザイン案の下の余白（26）は端末のホームインジケータの代わりなので、端末の下の安全な領域があればそれを使い、ない端末（Web など）では 8 にする。画面の中身はタブの上で終わる | Home などの下 |
| `AppReservationSteps` | 予約の流れの「メニュー・日時・確認」 | BookMenu・BookDate・BookConfirm |
| `AppDialog` | `normal`・`danger`・`caution`・`discard` | DialogsUser（D-xx）・DialogsAdmin（A-xx） |
| `AppOptionSheet` | 選択肢のボトムシート | SheetsToasts（S-01） |
| `showAppSnackBar` | トースト。`success`・`info`・`error` | SheetsToasts（T-02・T-03・T-07） |
| `AppPlaceholderBox` | 写真・地図などの代わりの枠 | メニュー画像・お店の画面 |
| `AppIcon` | 線のアイコン 27 種類 | 各画面の SVG |

主ボタンの地の色・文字の色・角・文字は `AppTheme.primaryButtonStyle`（`lib/core/theme/app_theme.dart`）だけで決め、テーマの `FilledButton`・`AppPrimaryButton`・`SaveButton` が使います。最小の大きさも、ふつうはここの値（44×54）で、`SaveButton` だけが横幅いっぱい（高さ 54）に差し替えます。`AppPrimaryButton` は、内側の余白と、危険な操作のときの地の色（`danger`）を足します。入力欄の地の色・最小の高さ・内側の余白・枠線は、テーマの `inputDecorationTheme` だけで決め、`AppLabeledTextField` はそれに従います。

読み込み中と失敗の表示は `AsyncSection`（失敗の「再試行」は `RetryButton`）を、書き込みの成功と失敗の知らせは `showWriteSucceeded`・`showWriteFailed` を使います。

## 言葉づかい

文言は `lib/l10n/app_ja.arb` にまとめ、画面に直接書きません。用語は [GLOSSARY.md](../GLOSSARY.md) に合わせます。

- です・ます調で、短く書きます。今の文言には、感嘆符と絵文字はありません。
- お客さんにはていねいに呼びかけます（「次回のご予約」、名前は `{name} 様`。ただし、ホームの上部だけは `{name} さん` です）。スタッフの画面は名詞の見出しで簡潔にします（「予約管理」「営業時間・予約枠」）。
- ボタンは、押すと何が起きるかをそのまま書きます（「確認画面へ」「キャンセルする」「保存する」）。やめる選択肢は、多くは「戻る」です（ほかに、ボトムシートとメニューの削除の「キャンセル」、当日の電話のダイアログの「閉じる」、変更の破棄の「編集を続ける」があります）。
- 操作を確かめるダイアログ（キャンセル・ログアウト・変更の破棄）の題名は、問いかけです（「この予約をキャンセルしますか？」）。取り返しがつかないことは、本文に一文で書いています（「キャンセル後は元に戻せません。」）。知らせるだけのダイアログの題名は、言い切りです（「この時間は先に予約が入りました」）。
- 失敗の知らせは、何が起きたかと、どうすればよいかを書きます（「保存できませんでした。通信状況を確認して、もう一度お試しください」）。
- 入力欄の案内は、実際に入る例にします（「山田」「ヤマダ」「090-1234-5678」）。

## 新しい画面を作るとき

1. 画面のデザイン案を `docs/design/` に足します（[client-materials.md の「デザインを更新する手順」](client-materials.md#3-デザインを更新する手順)）。Claude Design で作るときは、Claude の Design System の写しを使うと、この文書の色・フォントで作れます。
2. 色は `AppColors`、寸法は `AppSizes` か画面ごとの `*Sizes` の定数を使います。デザイン案に新しい値があるときは、定数を足します。
3. 部品は `lib/core/widgets/` のものを使います。
4. アイコンは `AppIcon`、文言は ARB を使います。
5. 幅 390 と、文字を大きくしたときに崩れないかを確かめます。スクリーンショットはデザイン案の同じ画面と並べて PR に貼ります。

## 変えるときの順番

見た目の決まりを変えるときは、次の順番にします。逆の向き（Artifact の写しだけを直す）にはしません。

1. アプリのコード（`lib/core/theme/`・`lib/core/widgets/`）と、デザイン案（`docs/design/`）を直します。
2. 同じ PR で、この文書を直します。
3. Claude の Design System の写しを直します。

Claude の Design System の写しは、作った人のアカウントに属します。手元にないとき（担当者が替わったときなど）は、Claude Code で「`docs/design-system.md` と `lib/core/theme/` から Design System を作って」と頼むと、作り直せます。

## 今のずれと提案

ここに書くのは、今のコードで見つかったずれと、揃えるための**提案**です。決まりではありません。直すときは、作業項目にしてから直します。

- **主ボタンの処理中の表示が 2 通りあります。** `AppPrimaryButton` の `busy` は進行表示と文字を並べ、`SaveButton` の保存中は進行表示だけを出します。そろえると見た目が変わるので、そのままにしています。
- **取り返しのつかない操作のボタンの色が、画面によって 2 通りあります。** 画面の中のキャンセル・削除のボタンの文字は、お客さんの予約詳細のキャンセル（`TextButton`）とメニューの編集の削除（`TextButton`）が `accent`、スタッフの予約一覧のキャンセル（`_CancelButton`）が `danger` です。どれも押したあとの確かめのダイアログの危険なボタンは `danger` です。2 つの色は近い赤（`#B4472E` と `#B23A2E`）ですが、どちらかにそろえると見た目が変わるので、そのままにしています。そろえるかどうかと、どちらにそろえるかは、別の作業項目で決めます。
- **部品を使わずに組んでいる所があります。** スタッフの予約一覧のキャンセルのボタン（`_CancelButton`）は、共通の部品ではなく、画面の中で `OutlinedButton` を組んでいます（寸法と色は `StaffReservationsSizes` と `AppColors` の定数）。部品に寄せるかどうかは、共通の段を決めるときに決めます。
- **`AppSizes` に画面だけの値が多く入っています**（メニュー管理・営業時間・予約の流れ・ログインなど）。ほかの画面は画面ごとのファイルに分かれているので、分け方をそろえるとよさそうです。
- **共通の段がありません。** 余白は 20 種類以上、角は 12 種類、文字の大きさは 14 種類あります。段を決めるかどうかは、デザイン案を作る人と相談して決めます。
- **同梱している Zen Maru Gothic の 500 は使っていません**（見出しはすべて 700）。
- **直接の色や寸法を防ぐ仕組みはありません。** 決まりは文書だけです。
