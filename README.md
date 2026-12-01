# 整体院の予約アプリ（Flutter × Firebase）

[![CI](https://github.com/appforet/flutter-reservation-app/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/appforet/flutter-reservation-app/actions/workflows/ci.yml)
[![coverage](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fappforet%2Fflutter-reservation-app%2Fbadges%2Fcoverage.json)](#6-テストの方針)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

1 人で営業している整体院（架空の 1 店舗）のための予約管理アプリです。お客さんはメニューと空き枠を選んで予約・キャンセルでき、スタッフは日付ごとの予約一覧と、営業時間・休業日・メニューの設定を扱えます。
二重予約は、Cloud Functions を使わずに Firestore のトランザクションとセキュリティルールで防いでいます。

## 1. デモ

**公開デモ（Web 版）: https://flutter-reservation-app-cfe3b.web.app/**

- 登録は要りません。最初の画面（ようこそ）の「ログイン」で開くログイン画面の「お客さんとして試す」で、自分専用の匿名アカウント（例: ゲスト-A1B2）が作られます。「スタッフとして試す」は、共用のデモ用スタッフアカウントで入ります。
- 毎日、夜中から朝のあいだ（日本時間）に、アカウント・予約・プロフィール・設定が初期状態に戻ります（[毎日のリセット](#毎日のリセットを有効にする)）。お客さんとして試すと、プロフィール編集でお名前・電話番号・生年月日・お身体についてを保存できますが、デモ用スタッフアカウントから読めるので、本物の情報は入れないでください（画面にも注意書きを出しています）。
- 画面遷移図: [docs/screen-flow.md](docs/screen-flow.md)（[クライアント向けの資料](#クライアント向けの資料)）

## 2. スクリーンショット

**お客さん（スマホ版・iOS シミュレータ）**

| ホーム | 日時選択 | マイページ |
| --- | --- | --- |
| <img src="docs/screenshots/ios-home.png" width="240" alt="スマホ版のお客さんのホーム。次回のご予約・予約する・メニューと、下のタブ（ホーム・予約する・お店・マイページ）"> | <img src="docs/screenshots/ios-datetime.png" width="240" alt="スマホ版の日時選択。今日から 7 日の空き枠の表（◎・×・休・−）で時間を選び、確認画面へ進む"> | <img src="docs/screenshots/ios-mypage.png" width="240" alt="スマホ版のマイページ。お名前・ご予約中の予約・ログアウト"> |

**ログインしていない人・スタッフ（Web 版・ブラウザ）**

| ようこそ | 管理者のホーム | スタッフの予約一覧 |
| --- | --- | --- |
| <img src="docs/screenshots/web-welcome.png" width="240" alt="Web 版のようこそ。アカウントを作成・ログイン・登録せずにお店の情報を見る"> | <img src="docs/screenshots/web-staff-home.png" width="240" alt="Web 版の管理者のホーム。本日の予約・今週の予約・本日の空き、本日のスケジュール、管理メニューと、下のタブ（ホーム・予約・メニュー・店舗）"> | <img src="docs/screenshots/web-staff-reservations.png" width="240" alt="Web 版のスタッフの予約一覧。週の日付の切り替え、状態での絞り込み、選んだ日の予約"> |

- スマホ版はストアに出さず、TestFlight などでの配布もしていません。開発者がシミュレータ（iPhone 17・iOS 26.2）で動かして撮ったものです（Web 版と同じ機能が動くことを確かめるため）。
- どちらも、手元のエミュレータに初期データ（`make seed`）を入れて撮っています（スマホ版は 2026-11-29、Web 版は 2026-11-27）。お客さんは「お客さんとして試す」で入り、画面から予約を 1 件作ったあとの表示です。スタッフは「スタッフとして試す」で入っています。
- Web 版は、スマホの幅を基準にした画面を、広い画面では中央に幅を固定して表示します。

## 3. 機能の一覧

**ログインしていない人**

- 最初の画面（ようこそ）から、ログイン・アカウント登録に進む。「登録せずにお店の情報を見る」で、ログインしなくても営業時間・定休日・電話番号を見る

**お客さん**（下のタブ: ホーム / 予約する / お店 / マイページ）

- ホームで、次回のご予約、メニュー、お店の情報を見る。メニューのカードを押すと、そのメニューの日時選択に進む
- メニュー（名前・所要時間・料金）を選び、週の表の空き枠（◎）から日時を選んで、内容を確認してから予約する
- お店で、営業時間・定休日・住所・電話番号を見て、「電話する」でお店に電話をかける（アクセス・駐車場・地図・院長紹介・院内の様子は仮の表示）
- マイページで、自分の予約を「ご予約中」と「予約履歴」に分けて見る。予約を押すと予約詳細が開き、キャンセル受付期限（既定は予約日の前日まで。スタッフが変えられる）までなら自分でキャンセルする
- ほぼ同時に他の人が同じ時間を予約したときは、そのことを知らされて、選んでいたメニューと日付のまま日時選択に戻る

**スタッフ**（下のタブ: ホーム / 予約 / メニュー / 店舗）

- ログインすると、管理者のホームで本日・今週の予約の件数と本日の空きの枠数、本日のスケジュールを見る
- 予約一覧で、週（月曜〜日曜）を切り替えて日ごとの件数を見て、選んだ日の予約を状態（予約確定・来店済み・キャンセル）で絞り込んで見る。開始時刻の前なら、当日でもキャンセルする
- 営業時間・予約枠（「店舗」のタブ）で、曜日ごとの営業時間と定休日、日付を指定した休業日を設定する。変更が予約済みの予約にかかるときは、保存の前に件数を知らされる
- メニュー管理で、メニューを登録・編集・削除する（画像のアップロードは準備中）

**共通**

- 予約できるのは翌日から 30 日後まで（スタッフが「予約を受け付ける期間」「当日予約の締切」で変えられる。公開中のデモは、毎日のリセットで当日予約の締切を「開始 2 時間前」に戻すので、当日も予約できる）、1 人が持てる予約は同時に 3 件まで、予約枠の間隔は 30 分（スタッフが「予約枠の間隔」で 60 分にも変えられる）
- 読み込み中・失敗・オフラインの表示、URL（`/home`・`/mypage`・`/staff/home`・`/staff/reservations` など）での画面の直接表示、役割による画面の振り分け

詳しい決まりは、要件定義 [docs/prd.md](docs/prd.md) にあります。

## 4. 技術の構成と設計の方針

| 項目 | 使っているもの |
| --- | --- |
| アプリ | Flutter 3.47.5（`.fvmrc` で固定）・Dart。Web・iOS・Android で同じコード |
| 状態管理・画面の移動 | Riverpod（コード生成）・go_router |
| データ | Firebase Auth（メールアドレスとパスワード・匿名）・Cloud Firestore・Firebase Hosting。無料プラン（Spark）のまま |
| 開発者用のスクリプト・ルールのテスト | Node.js（TypeScript）・Firebase Admin SDK・`@firebase/rules-unit-testing` |
| CI・定期実行 | GitHub Actions |

構成の図・データモデル・処理の順番（シーケンス図）は、設計資料 [docs/architecture.md](docs/architecture.md) にまとめています。決めた理由は、[Issue #1](https://github.com/appforet/flutter-reservation-app/issues/1) の「Technical Decisions（技術的な決定）」に番号付きで書いています。

設計の方針:

- **機能ごとのフォルダと 4 つの層**: `lib/features/` の下に機能（`auth`・`home`・`reservation`・`staff_home`・`staff_reservation`・`store_settings`・`menu`）を置き、その中を次の 4 つの層に分けています（使わない層のフォルダは作りません）。層の分け方と依存の向きは、Flutter と Firebase の講座のコード [flutter-firebase-masterclass](https://github.com/bizz84/flutter-firebase-masterclass) の controller-service-repository の形に合わせました（仕様書 [Issue #1](https://github.com/appforet/flutter-reservation-app/issues/1) の技術的な決定 24〜27）。
  - `presentation`: 画面と、画面の状態を持つコントローラー（`AsyncNotifier`）
  - `application`: 複数のリポジトリを組み合わせるサービス（予約の確定・キャンセルなど）と、組み合わせて読むプロバイダー（空き枠の判定など）
  - `data`: Firestore・Firebase Auth を読み書きするリポジトリの具体的なクラスと、そのプロバイダー
  - `domain`: データの型と純粋なロジック。Flutter・Firebase・Riverpod に依存しません

  参照は `presentation` → `application` → `data` → `domain` の向きだけで、この向きならほかの機能のものも使います（例: ホームの画面が `menu` の公開中のメニューを読む）。ほかの機能の `presentation` から使うのは画面の部品（widget）だけで、選んだメニューのように画面をまたぐ値は URL（`/reserve?menuId=<ID>`）で渡します。機能をまたぐもの（ルーティング・時計・ログ・共通の部品など）は `lib/core/` に置き、`lib/core/` はルーティングのほかは機能を参照しません。この決まりは、`lib/` の import を読むテスト（[test/architecture/](test/architecture/)）で確かめています。

  手本と違えているのは、次の 3 つです（技術的な決定 25）。
  - Firestore との変換を、モデル（`domain`）ではなくリポジトリのクラス（`data`）に置いています。日時を Firestore の `Timestamp` で持ち、セキュリティルールもその型で判定するので、変換をモデルに置くと `domain` が Firestore を知ってしまうためです。
  - 機能をまたぐものを、`lib/src/` の直下に並べず、`lib/core/` の下にまとめています。名前と場所が違うだけで、考え方は同じです。
  - データの型を、手書きや `equatable` ではなく `freezed` で作っています。等しさと `copyWith` を自動で正しく作るためです。
- **テストで差し替えられる境界**: 画面・コントローラー・サービスは Firebase を直接呼ばず、リポジトリのクラス越しに使います。リポジトリのインターフェースは作らず、テストでは、そのクラスを `implements` した手書きの偽物に、Riverpod の上書きで差し替えます。テストの準備（`test/support/app_harness.dart`）で、すべてのリポジトリをまとめて偽物に差し替えるので、差し替え忘れで本物の Firebase に触れることはありません。現在時刻・乱数・環境の設定・ログ出力・URL を開く処理も Riverpod で提供し、テストで固定の値や記録用のものに差し替えます（テスト方針 1）。
- **サーバーなしで守る**: Cloud Functions は使いません。書き込みはすべて `runTransaction` で行い、データの正しさはセキュリティルール（`firestore.rules`）で保証します（技術的な決定 2・6・9）。
- **拡張に備えたデータの形**: データは `stores/{storeId}` の下に置き、予約が占有する時間は担当者ごとに記録します。MVP では店舗も担当者も 1 件ですが、データの形とルールを変えずに増やせます（[今後の拡張](#今後の拡張)）。
- **文言は 1 か所に**: 画面の文言は日本語だけの ARB ファイル（`lib/l10n/app_ja.arb`）にまとめています（技術的な決定 58）。

### 色・寸法・フォント

- 色は 20 色で、デザイン案の名前（`bg`・`primary`・`pd` など）のまま `lib/core/theme/app_colors.dart` に置いています。内訳は、デザイン案の配色「森グリーン」の 12 色、あとから足したデザイン案の `danger`・`dangerSoft`、アプリで足した `accentText`（`accentSoft` の地の上の文字。コントラストのため）、デザイン案に直接の値で書かれていた 5 色（`toastIcon`・`scrim`・`dialogShadow`・`saturday`・`sunday`）です。画面には直接の色の値（`Color(0x…)`）を書きません。部品の寸法と文字の大きさも、デザイン案の inline style の値を `lib/core/theme/app_sizes.dart` の定数にしています。
- デザイン案で繰り返し使う部品（上部のバー・主ボタン・枠線のボタン・ラベル付きの入力欄・カード・状態のバッジ・セクションの見出し・予約の流れのステップ表示）は `lib/core/widgets/` にあり、画面はこれらを組み合わせて作っています。高さは最小の値として使い、文字の大きさを上げると部品が伸びます。
- フォントは、見出しが Zen Maru Gothic（500・700）、本文が Noto Sans JP（400・500・700）です。`assets/fonts/` に同梱し、実行時に取りに行きません。ファイルは、ASCII・JIS X 0208 の全文字（かな・記号・第 1・第 2 水準の漢字）・CP932 の拡張文字（① ㈱ や、名前に使う 髙 﨑 など）・アプリの文言に使う文字に絞ったサブセットです。ARB に足した文字がフォントにないときは、`test/core/theme/app_fonts_test.dart` が失敗します。作り直すときは `python3 tool/fonts/subset_fonts.py` を実行します（fontTools が必要です）。ライセンス（SIL OFL）は `assets/fonts/` に同梱し、アプリのライセンスの一覧（`LicenseRegistry`）に登録しています。
- アプリのアイコンはデザイン案の「アプリアイコン・ロゴ」の A 案（`docs/design/AppIcon.dc.html`）、起動画面は「スプラッシュ」（`docs/design/Main.dc.html`）です。作り直すときは `sh tool/app_icon/regenerate.sh` を実行します（Pillow と rsvg-convert が必要です）。デザイン案から元画像を作り（`tool/app_icon/generate.py`）、`flutter_launcher_icons` と `flutter_native_splash`（設定は `pubspec.yaml`）で各プラットフォームの画像を作ります。この 2 つのツールは、アプリの依存に入れると開発用の依存の版が下がるので、`tool/app_icon/pubspec.yaml` で版を固定しています。Web の起動画面は `web/index.html` に手で書いてあり、読み込み中と分かるよう、下の 3 つの点だけを CSS で描いて順に明るくしています。Android 12 からの起動画面は、OS の決まりで中央のロゴしか出せず、店名などの文字は出ません。

### `firebase_options.dart` をリポジトリに含めている理由

`lib/firebase_options.dart`（`flutterfire configure` が作るファイル）の API キーやプロジェクト ID は、アプリがどの Firebase プロジェクトに接続するかを示す識別用の値です。Web 版ではブラウザに必ず届くので、隠すことはできず、隠す必要もありません。
データは、この値を知っている人が誰でも API を呼べる前提で、セキュリティルールで守っています（技術的な決定 13）。

### デモ用スタッフアカウントの値を埋め込んでいること

「スタッフとして試す」で使うデモ用スタッフアカウントのメールアドレスとパスワードは、**公開前提の値として**アプリに埋め込んでいます（`lib/features/auth/domain/demo_staff_account.dart`。開発者用のスクリプトの `tool/firebase/demo_staff_account.json` と同じ値で、テストで突き合わせています。技術的な決定 15）。
誰でもこのアカウントで Firebase Auth の API を直接呼べるので、パスワードを変えられても、毎日のリセットでアカウントを作り直して元に戻します（[割り切った点](#割り切った点)）。

### 下部タブの見た目

お客さん・スタッフの下部タブは、デザイン案の `nav` に合わせた、画面の下の端に置くタブです（`lib/core/widgets/app_tab_bar.dart` の `AppTabBar`、#87 要件 8・9）。どの端末でも同じ見た目です。

- surface の地に、上に line の線を引きます。選んでいるタブは、アイコンに soft の丸い地を敷き、アイコンと名前を pd の色にします。
- デザイン案の下の余白（26）は、端末のホームインジケータの場所の代わりに描かれたものなので、端末の下の安全な領域があればそれを使い、ない端末（Web など）では 8 にしています。
- タブの名前の文字は、文字の大きさの設定に合わせて 1.5 倍まで大きくします。4 つのタブを幅 390 の画面に並べても、名前が切れたりはみ出したりしない上限です（`test/core/widgets/app_tab_bar_test.dart` で文字の大きさ 2.0 を確かめています）。
- 画面の中身は、タブの上で終わります（タブに隠れません）。外枠（`AppTabScaffold`）の中の画面では、`MediaQuery` の下の余白は 0 になります。

## 5. 二重予約を防ぐ仕組みの説明

予約が占有する時間を 30 分ごとに分け、担当者ごとに「占有の記録」を 1 件ずつ作ります。記録のドキュメント ID は開始時刻なので、同じ担当者の同じ時間の記録は 1 件しか存在できません。
予約の確定では、予約本体と所要時間ぶんの占有の記録を 1 回のトランザクションで書くので、2 人がほぼ同時に同じ時間を確定しても、成功するのは先に書き込めた 1 人だけで、もう 1 人には何も書かれません。
セキュリティルールは、占有の記録を予約本体と同じ書き込みの中でだけ作れるようにし、すでにある記録の書き換えを拒むので、アプリを通さずに API を呼んでも二重予約は作れません。
処理の順番は、設計資料のシーケンス図「[予約の確定と二重予約の防止](docs/architecture.md#予約の確定と二重予約の防止)」にあります。

## 6. テストの方針

5 種類のテストで確かめています。合格ラインのカバー率は設けていません（上のバッジは、`main` の `flutter test --coverage` の行のカバー率です。テストで読み込まれた `lib/` のファイルを数え、生成されたファイルも含みます）。

| 種類 | 対象 | 実行 |
| --- | --- | --- |
| 単体テスト | 空き枠の計算・予約できる期間・キャンセルの期限・同時 3 件の上限・入力チェック。境界の値（閉店ぎりぎりの枠、30 日後ちょうど、前日 23:59 など）を含める | `make test`（`flutter test`） |
| ウィジェットテスト | 各画面の読み込み中・空・失敗・成功の表示、ボタンの有効・無効、確定の二度押し、枠の競合とエラーの種類ごとの画面の動き | `make test` |
| ロボットテスト | 画面をまたぐ一連の操作（ログイン → 予約 → 一覧 → キャンセル、休業日の追加 → お客さんの画面で選べない など）。偽物のリポジトリで動かす | `make test`（`test/robot/`） |
| セキュリティルールのテスト | 二重予約・他人の予約・役割・キャンセルの期限・項目と大きさの制限など | `make test-rules`（エミュレータが要る） |
| 統合テスト | Chrome でアプリを動かし、エミュレータに本物のリポジトリの実装で接続して、予約が一覧に出ること・同じ時間の 2 件目が拒否されること | `make test-integration`（エミュレータと ChromeDriver が要る） |

- 偽物のリポジトリは手書きのクラスで作ります。Stream で値を流し直せるので、リアルタイムの更新と確定の時点での競合を再現できます。
- 呼ばれ方（どのメソッドを、どの引数で、何回呼んだか、呼ばなかったか）そのものを確かめたい単体テストでは、`mocktail` を使ってよいことにしています。`pubspec.yaml` には、最初に使う作業項目で足します（仕様書の [Issue #1](https://github.com/appforet/flutter-reservation-app/issues/1) のテスト方針 2・技術的な決定 32）。
- 層の依存の向きの決まり（[設計の方針](#4-技術の構成と設計の方針)）は、`lib/` の import を読むテスト（`test/architecture/`、`make test` に含む）で確かめます。`domain` が Flutter・Firebase・Riverpod を import している、上の層を import している、`lib/core/` のルーティング以外が機能を import している、のどれかがあれば失敗します。決まりを確かめられないファイルが出ないように、機能のフォルダの中で 4 つの層のどれにも入っていないファイルがあっても失敗します。ほかの機能の `presentation` から画面の部品以外を使っていないかは、ファイルからは見分けにくいので、レビューで見ます（テスト方針 12）。
- 見た目の画像比較テストと、本物の Firebase プロジェクトに接続するテストは書いていません。
- CI（`.github/workflows/ci.yml`）は、プルリクエストと `main` へのプッシュのたびに、コード生成・静的解析・テスト（カバー率の計測）・Web 版のビルド（`check`）、ルールとスクリプトのテスト（`firebase`）、統合テスト（`integration`）を行います。iOS / Android のビルドは含めません。
- `main` へのプッシュでは、`coverage-badge` のジョブがカバー率を計算し、バッジ用のブランチ（`badges`）の `coverage.json` に書きます。外部のサービスやシークレットは使いません。バッジは shields.io がこのファイルを読んで表示するので、リポジトリが公開されてから表示されます。

## 7. 手元での動かし方

### 準備

- Flutter は [fvm](https://fvm.app/) で、`.fvmrc` の版（3.47.5）を使います。fvm を通さない `flutter` では動きません。
- エミュレータ・開発者用のスクリプト・ルールのテストには、Node.js 24.12 以上と Java 21 以上が要ります。

```sh
make setup        # パッケージの取得とコード生成（*.g.dart・*.freezed.dart はリポジトリに含めない）
make setup-node   # Firebase CLI と、スクリプト・ルールのテストの依存パッケージ
```

`make` だけを実行すると、コマンドの一覧が出ます。

### アプリを動かす

ターミナルを 2 つ使います。エミュレータ（Auth と Firestore）に接続するので、本物の Firebase には書き込みません。

```sh
make emulators   # ターミナル 1: エミュレータを起動したままにする（終了時にデータを .emulator-data に保存する）
make seed        # ターミナル 2: 初期データ（デモ用スタッフアカウント・メニュー・サンプル予約など）を入れる
make dev         # ターミナル 2: エミュレータに接続して、アプリを Chrome で起動する（make dev DEVICE=<端末の ID> で iOS / Android）
```

エミュレータへの接続は、`--dart-define-from-file=config/dev.json`（`"USE_EMULATOR": true`）で切り替えます。指定なしのビルドは本物の Firebase プロジェクトに接続します。

### テスト

```sh
make check            # コード生成・静的解析（fvm flutter analyze）・テスト（fvm flutter test）をまとめて実行する
make check-firebase   # スクリプトの型の検査と、セキュリティルール・スクリプトのテスト（エミュレータを自動で起動する）
make test-integration # 統合テスト（下の「統合テスト（Web とエミュレータ）」の準備が要る）
```

統合テストとセキュリティルールのテストは、エミュレータの起動が要るので、`make check` には含めず、別のコマンドで実行します。

### 開発者用のスクリプトとセキュリティルールのテスト

TypeScript のスクリプトとテストを `tool/firebase/` に置いています（Node.js 24.12 以上。手元と CI では、Firebase CLI が対応している 24 系を使います。エミュレータの起動には Java 21 以上が必要です）。
Node.js が `.ts` をそのまま実行するので、JavaScript への変換の手順はありません。型の検査は `make typecheck-node`（`tsc`）で行います。
最初に依存パッケージを入れます。Firebase CLI もここで入り、`make emulators` などの Makefile のコマンドはこの CLI を使います（版を `package-lock.json` で固定して、手元と CI でそろえるためです）。

```sh
make setup-node
```

`package-lock.json` が変わったとき（依存パッケージを上げた、別のブランチに切り替えたなど）も、もう一度これを実行します。入れ直すと `node_modules` がいったん消えるので、エミュレータは止めておきます。

Node.js の依存パッケージを使う Makefile のコマンドは、実行のたびに次のことを確かめます。合わないときは、何もせずにエラーで止まります（自動では入れ直しません）。

- 入れてある依存パッケージが、今の `package-lock.json` のものか。中身で比べるので、ブランチを切り替えて戻っただけなら、そのまま使えます。
- Node.js の版（`tool/firebase/check_node_version.cjs`）。これは、`.ts` を実行するコマンド（`make seed`・`make staff-role`・`make typecheck-node`・`make test-firebase` など）だけが確かめます。`make emulators` など Firebase CLI だけを使うコマンドは、確かめません。

コード生成・静的解析・テスト（`make setup`・`make check`）には、Node.js は要りません。エミュレータ（`make emulators`）は Firebase CLI を使うので、`make setup-node` が要ります（別に入れた CLI を使うときは `make emulators FIREBASE=firebase`）。

#### 初期データの投入・リセット

デモを初期状態に戻します。何度実行しても同じ状態になります（実行中に訪問者の書き込みが重なった場合を除きます。下の説明を参照）。

- デモ用スタッフアカウントを削除して、同じ UID・初期値で作り直します。メールアドレス・パスワード・表示名のほか、写真の URL や追加されたログイン方法なども残りません。そのあと、ほかのアカウントをすべて削除します。
  - デモ用スタッフアカウントを先に作り直すので、ほかのアカウントの削除が途中で失敗しても、スタッフはログインできます。
  - 作り直しの途中で失敗したときは、少し待ってやり直します（3 回まで）。3 回とも失敗したときだけは、デモ用スタッフアカウントがない状態でエラーで終わることがあります。もう一度実行してください。
  - 作り直すので、リセットの時点でログイン中だったデモ用スタッフも、匿名のお客さんと同じく、次のトークンの更新（最大 1 時間以内）でようこそ（ログインしていない人の最初の画面）に戻ります。
- 店舗の下のデータを初期状態に戻して、翌日以降の営業する 3 日ぶんのサンプル予約 4 件を入れ直します。
  - 初期データが持つドキュメント（店舗・スタッフの役割・営業時間・初期のメニューと担当者）は、消さずに初期値で上書きします。リセットの間も、スタッフの役割と設定がなくなる時間はありません。
  - それ以外（予約・占有の記録・休業日・追加されたメニューや担当者・ほかのメンバー・お客さんのプロフィールと次の会員番号）は、すべて消します。会員番号は 000001 からやり直します。
  - 削除は、消すものが残っていないことを確かめられるまで繰り返します。削除の途中で訪問者が書いて、予約と占有の記録の片方だけが残ることを防ぐためです。
  - サンプル予約が訪問者の予約と同じ時間でぶつかった場合は、少し待って削除からやり直します（3 回まで）。
    3 回ともぶつかるとエラーで終わりますが、店舗の設定とスタッフの役割は初期値に戻っているので、デモは使えます。もう一度実行してください。
  - 消すものがないことを確かめたあとに書かれて、サンプル予約とぶつからなかった訪問者の予約は、次のリセットまで残ることがあります（予約と占有の記録はそろっています）。

```sh
make emulators   # 別のターミナルで起動しておく
make seed        # エミュレータを初期状態に戻す
```

デモ用スタッフアカウントの値（公開前提）は `tool/firebase/demo_staff_account.json` にあります。アプリに埋め込む値もこれと同じにします。

#### スタッフの役割の付与・解除

指定したアカウントのメンバーのドキュメント（`stores/demo-store/members/{uid}`）を作る・消すスクリプトです。

```sh
make staff-role ARGS="grant --email someone@example.com"   # 付与（--uid <uid> でも指定できる）
make staff-role ARGS="revoke --email someone@example.com"  # 解除
```

スクリプトは `make` から実行します（直接実行すると、Node.js の版と依存パッケージの確認を通りません）。

#### ルールとスクリプトのテスト

```sh
make typecheck-node  # 型の検査
make test-rules      # セキュリティルールのテスト
make test-firebase   # セキュリティルールと、開発者用のスクリプトのテスト
make check-firebase  # 型の検査と上のテストをまとめて実行する（CI の firebase ジョブと同じ）
```

- エミュレータをテスト用に起動して実行し、終わると止めます。テスト用の設定（`firebase.test.json`）でポートを開発用と分けてあるので、`make emulators` を起動したままでも実行できます。テストどうしはポートが同じなので、2 つを同時には実行できません（別の worktree でも同じです）。
- テスト用のプロジェクト（`demo-reservation-app`）を使うので、開発用のエミュレータに保存したデータは消えません。
- 30 分の単位は、セキュリティルールでは `firestore.rules` の `slotMinutes()`、Node.js では `tool/firebase/src/constants.ts` の `SLOT_MINUTES` の 1 か所ずつにまとめています。

### 統合テスト（Web とエミュレータ）

`integration_test/reservation_test.dart` は、Web（Chrome）でアプリを起動し、Firebase のエミュレータ（Auth と Firestore）に、偽物ではない本物のリポジトリの実装で接続して確かめるテストです。次の 2 点を確かめます。

- 匿名ログインしたお客さんが、ホーム → 下のタブの「予約する」→ メニュー選択 → 表の ◎ →「確認画面へ」→ 内容の確認 → 確定 →「ホームに戻る」→ 下のタブの「マイページ」と進むと、その予約がマイページの「ご予約中」に出て、予約詳細で「予約確定」と表示される。
- サンプル予約と同じ時間に、本物のリポジトリの実装から直接予約を作ろうとすると、枠の競合のエラーになる。

Web では `flutter test integration_test` を使えないので、ChromeDriver を起動したうえで `flutter drive` で実行します。iOS / Android では実行しません。本物の Firebase プロジェクトには接続しません（`--dart-define-from-file=config/dev.json` を付けずに実行すると、接続する前に失敗します）。
`make test` には含まれません。CI では、プルリクエストごとに `integration` ジョブで実行します。

#### 準備（初回だけ）

- `make setup` と `make setup-node`（Node.js 24.12 以上・Java 21 以上が要ります。上の「開発者用のスクリプトとセキュリティルールのテスト」を参照）。
- 手元の Chrome と同じ版の ChromeDriver を入れます。次のコマンドで、Chrome for Testing の配布物を、リポジトリの外（`~/.cache/chromedriver`）に取得できます（版は Chrome の「設定 → Chrome について」で確かめます）。
  リポジトリの中で `--path` を付けずに実行すると、今のフォルダに `chromedriver/` ができるので、付けて実行します。

  ```sh
  npx @puppeteer/browsers install chromedriver@<Chrome の版> --path ~/.cache/chromedriver   # 例: chromedriver@157.0.8103.79
  ```

  PATH は通らないので、最後に表示されるパス（例: `~/.cache/chromedriver/chromedriver/mac_arm-157.0.8103.79/chromedriver-mac-arm64/chromedriver`）で起動します。下の手順の `<ChromeDriver のパス>` は、このパスです。
  Chrome が更新されて版が変わったら、新しい版で入れ直します。

#### 実行する（まとめて）

ターミナルを 2 つ使います。開発用のエミュレータ（`make emulators`）とポートが同じなので、止めておきます。

```sh
# ターミナル 1: ChromeDriver を起動したままにする
<ChromeDriver のパス> --port=4444

# ターミナル 2: エミュレータを使い捨てで起動し、初期データを入れてから統合テストを実行する（終わるとエミュレータも止まる）
make test-integration
```

`make test-integration` は、保存してある開発用のエミュレータのデータ（`.emulator-data`）を読み書きしません。

#### 実行する（1 つずつ）

うまく動かないときに、手順を分けて確かめる方法です。`make emulators` で起動すると、`make seed` が開発用のエミュレータのデータを初期状態に戻す（アカウントと予約が消える）ことに注意してください。

```sh
make emulators              # ターミナル 1: エミュレータ（Auth と Firestore）を起動する
<ChromeDriver のパス> --port=4444    # ターミナル 2: ChromeDriver を起動する

# ターミナル 3:
make seed                   # 初期データ（サンプル予約を含む）を入れる
fvm flutter drive --driver=test_driver/integration_test.dart --target=integration_test/reservation_test.dart -d web-server --dart-define-from-file=config/dev.json
```

- サンプル予約の日時は、`make seed` が「翌日以降の営業する日」に入れます。テストはエミュレータの占有の記録を読んで、その時間を特定します。
- テストは実行のたびに、新しい匿名のお客さんで予約を 1 件作ります（画面から、最初の週の表の 2 日目以降の最初の ◎ に）。`make seed` をやり直さなくても続けて実行できますが、予約は溜まっていき、空いている時間（◎）が最初の週になくなると失敗します。そのときは `make seed` で初期データを入れ直します。

### 本番の準備と公開（リポジトリの所有者が行う）

本番の Firebase プロジェクトへの反映は、すべて開発者が手元で手動で行います。CI からの自動デプロイはありません（技術的な決定 36）。次の手順は、自分の環境でこのリポジトリを公開し直すときのものです。

#### 1. Firebase プロジェクトを用意する

1. [Firebase コンソール](https://console.firebase.google.com/)でプロジェクトを作ります（無料プランのままで動きます）。Firestore のデータベースを作ります。
2. プロジェクト ID を、`.firebaserc` の `projects.default` と `Makefile` の `FIREBASE_PROJECT` に書きます。
3. `flutterfire configure` で、Web・iOS・Android のアプリを登録し、`lib/firebase_options.dart`・`firebase.json` の `flutter` の欄・`ios/Runner/GoogleService-Info.plist`・`android/app/google-services.json` を作り直します。
4. Authentication の「ログイン方法」で、**メールアドレスとパスワード**と**匿名**を有効にします。
5. Authentication の「設定」→「ユーザー アクション」を次のようにします（技術的な決定 17）。
   - **「削除を許可する」をオフ**: デモ用スタッフアカウントの値は公開しているので、その値で Auth の API を直接呼んでアカウントを削除されないようにするためです。アプリからのアカウントの削除はありません。Admin SDK での削除（毎日のリセット）には影響しません。
   - **「作成（登録）を許可する」はオン**: 匿名ログイン（お客さんとして試す）に要ります。
   - **「メール列挙保護」はオン**: ログインの失敗は、パスワード違いとアカウントなしを区別せずに同じ案内になります。
   - パスワードの変更は、この設定では防げません。毎日のリセットでアカウントを作り直して元に戻します。
6. 初期データを入れます（下の「スクリプトを本番に向けて実行する」）。

#### 2. Web 版とセキュリティルールを公開する

`firebase.json` にルール（`firestore.rules`）とインデックス（`firestore.indexes.json`）を登録しているので、**オプションなしの `firebase deploy` は、Web 版と一緒にルールとインデックスも本番に反映します。**
意図しない反映を防ぐため、対象を絞った次のコマンドを使います。どちらも、`tool/firebase` に入れた Firebase CLI（版を `package-lock.json` で固定したもの）で実行します。初回は `tool/firebase/node_modules/.bin/firebase login` でログインしておきます。

```sh
make deploy-rules   # ルールとインデックスだけを反映する（firebase deploy --only firestore）
make deploy-web     # Web 版をビルドして公開する（firebase deploy --only hosting）
make preview        # 公開中のデモを置き換えずに、7 日間有効なプレビュー用 URL に公開する
```

`make deploy-web` と `make preview` は、どちらもビルドの前にパッケージの取得（`pubspec.lock` のとおり）とコード生成を行います。main を取り込んだあとに `make gen` を忘れても、生成ファイルが足りずに失敗することはありません。`pubspec.lock` と `pubspec.yaml` が食い違っているときは、ロックと違う版で公開しないよう、ビルドの前に止まります（`make setup` で解決し直してから実行します）。

ルールを変えたときは、アプリより先にルールを反映します（新しいアプリが、古いルールで拒否される書き込みをしないように）。

ルールの動きは、エミュレータでだけ確かめています。次の 2 点は、エミュレータと本番のルールのエンジンで結果が違う可能性があります（本番では確かめていません）。

- 文字列の長さ（`size()`）を UTF-16 の単位で数えること。本番が別の数え方なら、絵文字などを含む名前の上限が、アプリの入力チェックとずれます。
- 見えない文字の判定のうち、Unicode の分類（`\p{Cf}` など）に頼っている部分。

#### 3. スクリプトを本番に向けて実行する

開発者用のスクリプト（`make seed`・`make staff-role`）は、`TARGET=production` を付けると本物の Firebase プロジェクト（`Makefile` の `FIREBASE_PROJECT`）に実行します。
**サービスアカウントの鍵ファイルは使いません。** 手元からは、アプリケーションのデフォルト認証情報で認証します。

```sh
gcloud auth application-default login
gcloud auth application-default set-quota-project flutter-reservation-app-cfe3b   # 必要なとき（下の説明）

make seed TARGET=production
make staff-role TARGET=production ARGS="grant --email someone@example.com"
```

- 実行の前に、確認としてプロジェクト ID の入力を求めます。入力できない場所では、`ARGS` に `--yes` を足します（`make seed TARGET=production ARGS=--yes`。付けないと、何も実行せずにエラーで終わります）。
- 認証情報がサービスアカウントの鍵ファイル（環境変数 `GOOGLE_APPLICATION_CREDENTIALS` が鍵ファイルを指している、など）のときは、接続する前にエラーで止まります（技術的な決定 14）。
- 実行先とプロジェクトは `TARGET`・`FIREBASE_PROJECT` で指定します。同じオプションを 2 回指定すると（`ARGS` に `--target`・`--project` を書いた場合など）、何も実行せずにエラーで終わります。
- プロジェクトが決まらないとき（`--project` に空の値を渡した、`.firebaserc` に既定のプロジェクトがない）は、エラーで終わります（別のプロジェクトに接続するのを防ぐためです）。
- `set-quota-project` について: Firebase Auth のユーザー管理の API（Identity Toolkit）は、利用者の認証情報で呼ぶときに「どのプロジェクトの割り当てで呼ぶか」（quota project）の指定を求めます。
  Admin SDK は、アプリケーションのデフォルト認証情報に保存された quota project（または環境変数 `GOOGLE_CLOUD_QUOTA_PROJECT`）を `x-goog-user-project` ヘッダーで送ります（`firebase-admin` 14.5.1 のコードで確認）。
  `gcloud auth application-default login` が quota project を自動で設定することもありますが、設定されなかった場合はアカウントの一覧・削除・更新が失敗するので、上のとおり明示的に設定します。GitHub Actions の定期実行（サービスアカウントとして呼ぶ）では要りません。
- 本番に向けた `make seed` は、GitHub Actions の毎日のリセット（サービスアカウントとして、Workload Identity 連携で認証）で、2026-11-21 に実行して確かめました（下の「毎日のリセットを有効にする」）。
- **手元から（利用者の認証情報で）本番に向けて実行する手順と、`set-quota-project` の手順は、まだ実行して確かめていません。** 初めて実行したときに、結果をこの README に反映します。

#### 4. `main` ブランチを保護し、リポジトリを公開する

1. Settings → Branches（または Rules）で `main` に保護を付けます（技術的な決定 40）。
   - 直接のプッシュを禁止し、プルリクエストを必須にする
   - 必須のステータスチェックに、CI の `check`・`firebase`・`integration` を指定する
   - マージの方法はスカッシュマージだけにする。承認者の人数の条件は付けない（1 人での開発のため）
2. Settings → General の「Danger Zone」で、リポジトリを公開（Public）に切り替えます。カバー率のバッジは、公開してから表示されます。

### 毎日のリセットを有効にする

`.github/workflows/reset-demo.yml` が、毎日 0:17（日本時間）に `make seed TARGET=production ARGS=--yes` を実行して、公開デモを初期状態に戻します（リセットの中身は下の「[初期データの投入・リセット](#初期データの投入リセット)」）。
GitHub の画面の Actions → 「公開デモのリセット」→ **Run workflow**（`main` を選ぶ）から、手動でも実行できます。

- GitHub の定期実行は、混み具合で数時間遅れることや、実行されないことがあります。2026 年 11 月は、5 時間 45 分〜8 時間半ほど遅れ、遅れると朝 9 時ごろに動きました。動かなかった日もありました（[#69](https://github.com/appforet/flutter-reservation-app/issues/69)）。時刻や分を変えても遅れは減らず、同じ時期に、ほかのリポジトリでも同じような遅れが報告されています。
  0:17 に 1 回だけ動かし、遅れて朝にリセットが済むことは許容しています（[#83](https://github.com/appforet/flutter-reservation-app/issues/83)）。前日の 23 時台に動かす案は、遅れたかどうかで、サンプル予約の 1 日目が訪問者から見て当日にも翌日にもなるので採っていません。
- 時刻は、`timezone: Asia/Tokyo` を付けて日本時間で書いています。毎時 0 分は定期実行が集中しやすいので避けています。
- GitHub Actions から Firebase への認証には、**Workload Identity 連携**を使います。GitHub が実行ごとに発行する ID トークンを、Google Cloud のサービスアカウントの短時間だけ有効な認証情報に替えるので、**鍵ファイルを作らず、シークレットにも何も置きません。**
- リポジトリの変数（下の手順の 4）を両方登録するまでは、定期実行はジョブを飛ばします（失敗の通知は出ません）。手動の実行は、変数がないときや、`main` 以外のブランチを選んだときに失敗します。

Google Cloud 側の設定は、[Cloud Shell](https://shell.cloud.google.com/) か、`gcloud auth login` した手元で行います。値は自分のものに替えてください。

```sh
PROJECT_ID=flutter-reservation-app-cfe3b
REPO=appforet/flutter-reservation-app   # 「オーナー/リポジトリ名」
# リポジトリの ID（名前を変えても変わらない）。gh がない場所では、手元で gh api repos/<オーナー>/<リポジトリ名> --jq .id を実行して値を書く。
REPO_ID="$(gh api "repos/${REPO}" --jq .id)"
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
SA="demo-reset@${PROJECT_ID}.iam.gserviceaccount.com"

# 1. 使う API を有効にする
gcloud services enable iamcredentials.googleapis.com sts.googleapis.com --project="$PROJECT_ID"

# 2. Workload Identity のプールと、GitHub を信頼するプロバイダーを作る。
#    連携の条件（attribute-condition）で、このリポジトリの main ブランチの、リセットのワークフローからの実行だけを受け付ける。
#    リポジトリは名前ではなく ID で照らし合わせる（名前の変更や移管のあとに、同じ名前で作られた別のリポジトリを通さないため）。
gcloud iam workload-identity-pools create github \
  --project="$PROJECT_ID" --location=global --display-name="GitHub Actions"
gcloud iam workload-identity-pools providers create-oidc reservation-app \
  --project="$PROJECT_ID" --location=global --workload-identity-pool=github \
  --issuer-uri="https://token.actions.githubusercontent.com" \
  --attribute-mapping="google.subject=assertion.sub,attribute.repository_id=assertion.repository_id,attribute.ref=assertion.ref" \
  --attribute-condition="assertion.repository_id == '${REPO_ID}' && assertion.ref == 'refs/heads/main' && assertion.workflow_ref == '${REPO}/.github/workflows/reset-demo.yml@refs/heads/main'"

# 3. リセット専用のサービスアカウントを作り、Firebase Auth のユーザー管理と Firestore の読み書きの権限だけを与える。
#    鍵は作らない（gcloud iam service-accounts keys create は実行しない）。
gcloud iam service-accounts create demo-reset --project="$PROJECT_ID" --display-name="公開デモのリセット"
gcloud projects add-iam-policy-binding "$PROJECT_ID" --member="serviceAccount:${SA}" --role=roles/firebaseauth.admin --condition=None
gcloud projects add-iam-policy-binding "$PROJECT_ID" --member="serviceAccount:${SA}" --role=roles/datastore.user --condition=None
#    このリポジトリ（から連携の条件を通った実行）だけが、このサービスアカウントとして動けるようにする。
gcloud iam service-accounts add-iam-policy-binding "$SA" --project="$PROJECT_ID" \
  --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github/attribute.repository_id/${REPO_ID}"

# 4. ワークフローが読むリポジトリの変数を登録する（秘密の値ではないので、シークレットではなく変数にする）。
gh variable set GCP_WORKLOAD_IDENTITY_PROVIDER --repo "$REPO" \
  --body "projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github/providers/reservation-app"
gh variable set GCP_SERVICE_ACCOUNT --repo "$REPO" --body "$SA"
```

設定のあと、Actions → 「公開デモのリセット」→ **Run workflow** で 1 回実行し、成功することを確かめます（この手順で設定し、2026-11-21 に成功を確かめています）。

- `--condition=None` は、プロジェクトにすでに条件付きの権限があるときに、条件を付けるかを聞かれて止まらないようにするためのものです。
- サービスアカウントを作った直後は、権限の付与で「サービスアカウントが存在しない」と出ることがあります。30 秒ほど待ってから、その行を実行し直します。
- 手元の `gcloud` で行うときは、ほかのプロジェクトの設定を書き換えないよう、このプロジェクト用の構成を作ってから行うと安全です（`gcloud config configurations create reservation-app` → `gcloud auth login` → `gcloud config set project <プロジェクト ID>`）。

この設定で、必ず押さえておく点が 3 つあります（技術的な決定 22）。

1. **連携の条件に、自分のリポジトリの ID・`main` ブランチ・リセットのワークフローを指定する。** 上の `--attribute-condition` です。ほかのリポジトリや、`main` 以外のブランチ・プルリクエスト、`main` にある別のワークフローからの実行は、トークンを替えられません。リポジトリは ID で照らし合わせるので、名前を変えた・移したあとに同じ名前で作られた別のリポジトリは通りません。名前を変えた・移したとき、ワークフローのファイル名を変えたときは、`workflow_ref` の条件を直します。
2. **連携先に与える権限は、Firebase Auth のユーザー管理（`roles/firebaseauth.admin`）と Firestore の読み書き（`roles/datastore.user`）だけにする。** プロジェクトの所有者・編集者の権限は与えません。漏れても、Hosting・ルール・課金の設定は変えられません。
3. **`main` のワークフローを書き換えられる人が、この権限を使えることになる。** 連携の条件でワークフローを `reset-demo.yml` に絞っていますが、`main` へのマージには承認の条件を付けていないので、リポジトリへの書き込みの権限を持つ人は、`reset-demo.yml` を書き換えたプルリクエストをマージして、全アカウントの削除や Firestore の書き換えができます。書き込みの権限を渡す相手を絞ってください。

#### 定期実行が止まったとき（60 日間動きがないとき）

公開リポジトリでは、リポジトリに 60 日間動き（コミットなど）がないと、GitHub が定期実行のワークフローを自動で止めます（技術的な決定 23）。止まると、デモは初期状態に戻らなくなります。再開は次のどちらかです。

- GitHub の画面の Actions → 「公開デモのリセット」に出る **Enable workflow** を押す（`gh workflow enable reset-demo.yml` でも同じ）。すぐに戻したいときは、続けて **Run workflow** で手動で実行する。
- 手元からスクリプトを実行する（`make seed TARGET=production`。上の「スクリプトを本番に向けて実行する」）。これはその場で 1 回戻すだけで、定期実行は再開しないので、あわせて上の再開も行います。

## 8. 割り切った点と今後の拡張

### 割り切った点

- **アプリ側だけで判定しているルールがある**: 「予約を受け付ける期間・当日予約の締切」「1 人が持てる予約は同時に 3 件まで」「営業時間内」は、確定の前にアプリが確かめるだけで、セキュリティルールでは保証しません（技術的な決定 7）。アプリを通さずに Firestore の API を直接呼べば、これらに反する予約を作れます。二重予約・他人の予約の読み書き・設定の変更・キャンセルの期限など、データが壊れたり他人に影響したりするものは、ルールで保証しています。
- **実運用には足りないものがある**: 公開デモのため、メールアドレスの確認・アカウントの削除・プライバシーポリシーは作っていません。実際の店舗で使うなら、これらが必要です。
- **レビューは AI と自己確認で行っている**: 1 人での開発のため、プルリクエストのレビューは AI によるコードレビューと自分での確認で行い、指摘と対応を PR のコメントに残しています。`main` へのマージに承認者の人数の条件は付けていません。
- **リセットの時点でログイン中だった人**: 毎日のリセットはアカウントを削除・作り直すので、その時点でログイン中だった匿名のお客さんとデモ用スタッフは、アプリの次回起動時（Web では再読み込みを含む）、またはログインのトークンが更新されたとき（最大 1 時間以内）にようこそ（ログインしていない人の最初の画面）に戻ります。削除済みのアカウントでも、トークンが有効な間は操作が成功することがあります（要件 72）。
- **デモ用スタッフアカウントの値は公開している**: パスワードの変更は Firebase Auth の設定では防げないので、毎日のリセットでアカウントを作り直して元に戻しています。アカウントの削除は、「ユーザー アクション」の「削除を許可する」をオフにして防いでいます。新規登録（API の直接の呼び出しを含む）は止めていないので、登録されたアカウントは次のリセットで消えます。スタッフはお客さんのプロフィールを読めるので、このアカウントで Firestore の API を直接呼べば、公開デモで保存されたプロフィールを誰でも読めます。そのため、公開デモのプロフィール編集には、本物の情報を入れないよう注意書きを出しています。
- **本番を操作できるのは、リポジトリの所有者 1 人**: 1 人での開発のため、手元から本番に向けてスクリプトを実行するのは所有者だけで、所有者自身の Google アカウント（`gcloud auth application-default login`）で認証しています。本番の権限を持つ人を増やす仕組み（グループでの権限の管理、実行の承認）は作っていません（下の「今後の拡張」の「チームで本番を運用する」）。
- **毎日のリセットは、時刻どおりとは限らない**: GitHub Actions の定期実行は、数時間遅れることや、飛ばされることがあります（上の「[毎日のリセットを有効にする](#毎日のリセットを有効にする)」）。飛ばされた日は、訪問者の予約やアカウントが、もう 1 日残ります。公開デモの片付けなので、無料で鍵ファイルなしに動かせる GitHub Actions を選び、この遅れは割り切っています。決まった時刻に確実に動かす必要がある本番では、Cloud Functions のスケジュール関数（Cloud Scheduler から時刻どおりに起動する。従量課金の Blaze プランが要る）などで動かし、失敗したら通知を受けて再実行できるようにします。
- **ほかにも**: App Check・reCAPTCHA は使わず、書けるデータの項目と大きさをルールで制限しています（技術的な決定 8）。エラーは開発時のログ出力だけで、Crashlytics などには送りません。デモ用スタッフアカウントの同時ログインは制限しません。

### 今後の拡張

MVP は 1 店舗・担当者 1 人ですが、データの形とコードの構成は、次の拡張をデータの移し替えなしで足せるようにしています（技術的な決定 54〜58）。

| 拡張 | 変えるところ |
| --- | --- |
| 店舗を増やす | データはすでに `stores/{storeId}` の下にあり、ルールも `storeId` ごとに判定しています。アプリの店舗 ID は `lib/core/store/store_id.dart` の `storeIdProvider` 1 か所で固定値を返しているので、ここを選んだ店舗（URL やログインしたメンバーの店舗）から返すように替え、店舗を選ぶ画面を足します。スクリプトの店舗 ID は `tool/firebase/src/constants.ts` の `STORE_ID` です。 |
| 担当者を選べるようにする | 占有の記録はすでに担当者ごと（`staffMembers/{staffMemberId}/slots`）で、ルールも担当者ごとに判定しています。担当者を選ぶ画面と管理する画面を足し、`lib/features/reservation/data/availability_repository.dart` の `assignedStaffMember`（MVP の 1 人を返す）を、選んだ担当者に替えます。空き枠の判定（組み合わせは `lib/features/reservation/application/slot_availability_providers.dart`、計算は `lib/features/reservation/domain/slot_availability.dart`）は担当者 1 人分の占有の記録を入力に取るので、「指名なし」は担当者ごとの結果を合わせて作ります。 |
| 特定の日の営業時間を変える | 休業日は日付ごとの例外（`dateOverrides/{yyyy-MM-dd}`）として持っています。同じドキュメントに `openTime`・`closeTime` を足し、`firestore.rules` の `dateOverrides` の項目の制限、`lib/features/store_settings/` の型と保存、空き枠の計算の入力を広げます。 |
| アプリ内でスタッフを追加する | スタッフの役割はメンバーのドキュメント（`stores/{storeId}/members/{uid}`）で持っているので、今は開発者用のスクリプトだけが書いている `firestore.rules` の `members` に、スタッフが書ける条件を足し、追加の画面を作ります。ルールは書き込みのたびにこのドキュメントを読むので、外した役割は次の操作から効きます。 |
| 文言を多言語にする | 画面の文言は `lib/l10n/app_ja.arb` にまとめ、`flutter gen-l10n` のクラスから使っています。`app_en.arb` などを足し、`lib/app.dart` で固定している `locale` を外します。 |
| 予約前日のリマインド通知・プッシュ通知 | 決まった時刻に動く処理と通知の送信が要るので、Cloud Functions（有料プラン）と Firebase Cloud Messaging を足します。今の構成（無料プランのまま、サーバーの処理なし）からは外れるので、MVP では作っていません。 |
| チームで本番を運用する | アカウントは共有せず、開発者を 1 人ずつプロジェクトに招待します。権限は人ではなく Google グループ（例: 本番の運用の担当者のグループ）に付けて、入る人・辞める人はグループへの出し入れだけで済むようにします。普段の開発はエミュレータで行えるので、本番の権限を持つ人は少なくできます。本番を変える定型の操作（スタッフの役割の付与など）は、毎日のリセットと同じく GitHub Actions の手動の実行にまとめ、人に本番の権限を渡さないようにします。GitHub の Environments で、実行の前に別の人の承認を必須にできます。公開リポジトリでは Actions のログを誰でも読めるので、メールアドレスなどの個人情報をログに出さないようにします。GitHub が使えないときに備えて、手元から実行できる人を所有者 1〜2 人だけ残します。 |

- 占有の記録の 30 分の単位は、Dart（`lib/features/reservation/domain/slot_minutes.dart`）・ルール（`firestore.rules` の `slotMinutes()`）・スクリプト（`tool/firebase/src/constants.ts`）の 1 か所ずつにまとめています。
- ルールが 1 回の書き込みで読めるドキュメントには上限があります（トランザクションでは 20 件まで）。占有の記録の単位を細かくしたり、所要時間の長いメニューを足したりするときは、120 分の予約の作成がルールのテストで成功するかを確かめます（技術的な決定 57）。

## 9. 開発の進め方

- 今の要件は、要件定義 **[docs/prd.md](docs/prd.md)** にまとめています。
- 仕様書・作業項目の書き方と、要件を決めてからマージまでの手順は、**[docs/development-process.md](docs/development-process.md)** にまとめています。
- 要件は、変えるたびに仕様書の Issue（`spec` のラベル。最初は **[Issue #1（予約管理アプリ MVP）](https://github.com/appforet/flutter-reservation-app/issues/1)**）で決めています。決めた理由（技術的な決定）・テスト方針と、決めるまでの質問と答え（Interview Ledger）は、それぞれの仕様書に残しています。要件を変える PR では、同じ PR で docs/prd.md も直します。
- 仕様書を、1 つずつ動くものを作れる作業項目（仕様書の子の Issue）に分け、作業項目 1 つにつきブランチ 1 本と PR 1 つで進めています。PR の本文に `Closes #番号` を書き、`main` へはスカッシュマージします。
- PR ごとに AI によるコードレビューを行い、指摘（`[must]`・`[should]` などの接頭辞付き）と対応を PR のコメントに残しています。
- コミットメッセージは Conventional Commits の形で、要約と本文は日本語です。
- 用語は [GLOSSARY.md](GLOSSARY.md) に従います。
- ライセンスは [MIT](LICENSE) です。

### クライアント向けの資料

仕様の説明資料・画面遷移図・画面のデザイン案は、このリポジトリを正本として管理します。Firebase Hosting には上げません（Hosting に公開するのは、アプリの Web 版だけです）。ただし、このリポジトリは公開しているので、`docs/` の中身は GitHub で誰でも読めます。見せてはいけない内容は置かないでください。
Claude の Artifact は作業用で、アカウントに属するため、担当者が替わると URL が変わります。お客さまには Artifact の URL を渡さないでください。

| 資料 | 置き場所 | 見方 |
| --- | --- | --- |
| 画面遷移図（Markdown と画像） | [docs/screen-flow.md](docs/screen-flow.md) と `docs/screen-flow/` | GitHub の上でそのまま読める |
| 入口のページ | `docs/client/index.html` | clone して手元のブラウザで開く（GitHub の上で開くと HTML のソースが出る） |
| 仕様の説明資料 | `docs/client/reservation-overview.html` | 同上 |
| 画面遷移図（HTML） | `docs/client/screen-flow.html`（生成） | 同上 |
| 画面のデザイン案（一覧・1 画面ずつ） | `docs/client/design/`（生成） | 同上（一覧は `design/index.html`） |

- **お客さまや引き継ぎ先に渡すとき**は、`docs/screen-flow.md` と `docs/screen-flow/` を渡します（GitHub の [docs/screen-flow.md](https://github.com/appforet/flutter-reservation-app/blob/main/docs/screen-flow.md) の URL を伝えるか、2 つをまとめて渡す）。HTML の資料も渡すなら、`docs/client/` をフォルダごと渡し、ブラウザで `index.html` を開いてもらいます（フォントを読むので、ネットにつながっている必要があります）。
- `docs/client/` は `web/` の外にあるので、`flutter build web` のビルドには入らず、Hosting にも上がりません。
- 以前 Hosting に置いていた `/client/` の URL を開くと、GitHub の `docs/screen-flow.md` に移ります（`firebase.json` の `redirects`。アプリの URL の書き換え（`rewrites`）より先に効くので、アプリは開きません）。

#### 画面のデザイン案

- 色・文字・余白・部品・言葉づかいの決まりは、**[docs/design-system.md](docs/design-system.md)**（デザインシステム）にまとめています。新しい画面を作るときは、先にこちらを読んでください。
- `docs/design/` は、Claude の Artifact の Design 形式の元データです。
  - `canvas.json`: 画面の並び順・グループ・メモ
  - `*.dc.html`: 1 ファイル 1 画面（28 枚。起動・アカウント、ホーム・お店・マイページ、予約の流れ、管理者の画面、配色の候補とアプリのアイコンの案、ダイアログ・ボトムシート・トーストの一覧）
  - 各画面の「カラーパターン」の調整項目（4 つの配色）は Artifact のまま残しています。アプリは「森グリーン」だけを使い、生成するプレビューも既定の森グリーンで描きます。
- `*.dc.html` は Design 専用の書き方（`{{ }}`・`<sc-for>`・`<sc-if>`）を含むため、そのままではブラウザで正しく表示できません。
  次のスクリプトで、ブラウザで見られる静的な HTML を `docs/client/design/` に、画面遷移図を `docs/client/screen-flow.html` に生成します（Node.js 18 以上、依存パッケージなし）。

  ```sh
  node tool/design_preview/build.mjs          # 生成する
  node tool/design_preview/build.mjs --check  # 生成結果が元データと一致しているか確かめる（make check-design と同じ。CI でも実行する）
  ```

  一覧ページと画面遷移図のレイアウトはスクリプトで決まるので、生成し直しても形は変わりません。`docs/client/design/` と `docs/client/screen-flow.html` は直接編集しないでください。
- 画面遷移図の Markdown 版（`docs/screen-flow.md`）も、`build.mjs` が同じ定義から生成します。直接編集しないでください。
  そこに貼る画像（`docs/screen-flow/` の PNG）は、生成のあとに次のスクリプトで撮り直します（Node.js 22 以上と Google Chrome が要ります。依存パッケージなし。フォントを読むのでネットにつないで実行します）。

  ```sh
  node tool/design_preview/capture.mjs  # 画像を撮り直す（make capture-design と同じ）
  ```

  PNG はフォントや OS で細かく変わるので、`--check` は画像の中身を比べません。要る画像がそろっているか・要らない画像がないかだけを確かめます。
  画面やつながりを変えたのに撮り直し忘れても CI は落ちないので、デザインを直したときは必ず撮り直してください。
  画面遷移図では、どの画面も 390×844 の端末で開いたときの見た目にして縮小して並べます。縦に長い画面は、上のバーと下のタブ・ボタンを残して、間の中身が切れます（`build.mjs` の `PHONE_FRAME_HEAD`）。「実物の大きさで開く」と一覧ページでは、画面の全体を表示します。
- 画面遷移図に載せる画面・つながり・矢印の言葉は、`tool/design_preview/build.mjs` の `SCREEN_FLOW` に書きます（`canvas.json` は Artifact から書き戻すと上書きされるため、そこには書きません）。
  デザイン案に画面を足したり名前を変えたりしたときは、`SCREEN_FLOW` の載せる画面か載せない画面のどちらかに入れます。どちらにもない画面があると、生成と `--check` が失敗します。
- 仕様の説明資料の画面の例は、`docs/client/design/screens/` の画面をそのまま埋め込んでいます。デザインを直して生成し直すと、説明資料の画面も変わります。

#### デザインを更新する手順

1. `docs/design/` の元データを Design の Artifact に読み込みます（今の元データは、利用者の Artifact「ななかまど整体 予約アプリ」から取り込んだものです）。
   Artifact が手元にない場合は、Claude に「`docs/design/` から Design の Artifact を作って」と頼むと、同じ内容の Artifact を作り直せます。
2. Artifact で画面を直します。
3. 直した `canvas.json` と `*.dc.html` を `docs/design/` に書き戻します。
4. `node tool/design_preview/build.mjs` を実行し、続けて `node tool/design_preview/capture.mjs` で画面遷移図の画像を撮り直して、生成結果と画像も一緒にコミットします。
5. お客さまや引き継ぎ先に渡しているときは、新しい `docs/screen-flow.md` と `docs/screen-flow/`（HTML の資料も渡しているなら `docs/client/`）を渡し直します。

