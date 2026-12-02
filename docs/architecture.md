# 設計資料

開発者・PM 向けに、いまの実装の構成・データ・処理の順番を、図と短い説明でまとめた資料です。

## 1. 読む人ごとの案内

| 知りたいこと | 読む資料 |
| --- | --- |
| アプリの使い方（どんな画面で、どう予約するか） | [画面遷移図](screen-flow.md)（GitHub の上で読める）と、仕様の説明資料 `docs/client/reservation-overview.html`（clone して手元のブラウザで開く。Hosting には上げていない） |
| 今の要件 | [docs/prd.md](prd.md)（要件定義） |
| 要件を決めた理由・経緯 | 仕様書の Issue（`spec` のラベル。最初は [Issue #1（予約管理アプリ MVP）](https://github.com/appforet/flutter-reservation-app/issues/1)。一覧は [docs/prd.md の変更の履歴](prd.md#変更の履歴仕様書)） |
| 公開とリセットの運用の手順 | [docs/operations.md](operations.md)（公開デモの運用）・[docs/tradeoffs.md](tradeoffs.md)（割り切った点と今後の拡張） |
| 手元での動かし方・テスト・開発者用のスクリプト | [docs/development.md](development.md)（開発ガイド） |
| 実際の案件でのリリースと鍵の管理の設計 | [docs/release-operations.md](release-operations.md)（このプロジェクトでは実施していない） |

- この資料は、「いまの実装がどうなっているか」の図と短い説明の正本です。仕様書の Issue と食い違ったときは、コードに合っているほうを正とします。
- 決めた理由は書き写しません。仕様書の番号付きの項目を、仕様書の番号と項目の番号で示します（例: 「#134 技術的な決定 5」）。仕様書の番号がないもの（例: 「技術的な決定 4」）は、[Issue #1](https://github.com/appforet/flutter-reservation-app/issues/1) の項目です。
- 画面遷移図は、この資料には載せません。上の [docs/screen-flow.md](screen-flow.md) を見てください。

## 2. 全体の構成とデータの流れ

構成図は、アプリが動いているときの構成と、作って本番に届けるまでの構成の 2 枚に分けています。

> 下の図の「画面・状態管理・サービス・リポジトリ」は、処理の役割の分け方です。フォルダの層（`presentation`・`application`・`data`・`domain`。技術的な決定 24〜27）と 1 対 1 ではありません（画面と状態管理は、どちらも `presentation` にあります）。層との対応は、図の下の表にまとめています。

### 動いているときの構成

この図で分かること: 使う人の操作が、アプリの画面・状態管理・サービス・リポジトリを通って Firebase に届くこと。読むときはリアルタイムの更新が画面まで流れ、書くときはトランザクションをセキュリティルールが判定すること。

```mermaid
flowchart LR
    subgraph People["使う人"]
        Browser["ブラウザ（Web 版）"]
        Phone["スマホ（iOS・Android）"]
    end

    subgraph App["Flutter アプリ（Web・iOS・Android で同じコード）"]
        UI["画面"]
        State["状態管理"]
        Service["サービス<br/>複数のリポジトリを組み合わせる処理"]
        Repo["リポジトリ"]
    end

    subgraph Firebase["Firebase（無料プランのまま）"]
        Hosting["Hosting<br/>Web 版を配信する"]
        Auth["Auth<br/>メールアドレスとパスワード・匿名"]
        subgraph Firestore["Firestore"]
            Rules["セキュリティルール"]
            Data["データ<br/>stores/demo-store の下"]
        end
        NoFunctions["※ Cloud Functions は使わない。<br/>二重予約などの正しさは、トランザクションと<br/>セキュリティルールで守る"]
    end

    Browser -- "Web 版を読み込む" --> Hosting
    Browser --> UI
    Phone --> UI

    UI -- "書く: 操作" --> State
    State -- "書く: 1 回書くだけの処理<br/>（例: メニューの保存）" --> Repo
    State -- "書く: 予約の確定・キャンセル" --> Service
    UI -- "書く: 認証の失効のあとのログアウト" --> Service
    Service -- "書く" --> Repo
    Repo -- "書く: 1 回のトランザクション" --> Rules
    Rules -- "判定して、許したときだけ書く" --> Data

    Data -. "読む: リアルタイムの更新" .-> Repo
    Repo -. "読む" .-> State
    Repo -. "読む: 組み合わせる値" .-> Service
    Service -. "読む: 組み合わせた結果<br/>（例: 設定の変更にかかる予約の件数）" .-> State
    State -. "読む: 表示する値" .-> UI

    Repo -- "ログイン・ログアウト・ログイン状態" --> Auth
```

- Firestore とのやり取りは、実線が書くとき、点線が読むときの流れです。読むときも、読める範囲はセキュリティルールが判定します（[データモデル](#3-データモデル)の「誰が読める」）。
- 画面・状態管理・サービスは Firebase を直接呼ばず、リポジトリ越しに使います。テストでは、リポジトリを偽物に差し替えます（テスト方針 1、Interview Ledger の L26）。
- サービスは、複数のリポジトリ（ほかの機能のものを含む）を組み合わせる処理です。今あるのは、店舗の設定の変更にかかる予約の数え上げ（[settings_impact_service.dart](../lib/features/store_settings/application/settings_impact_service.dart)）、認証・メンバー・`profile` のプロフィールのリポジトリを組み合わせて読むログイン状態と役割（お客さんのときは、プロフィールの確かめと、なければ作成までを含む。[app_session_provider.dart](../lib/features/auth/application/app_session_provider.dart)。アカウント登録の入力は、登録で作ったアカウントの uid と一緒に [signup_profile_input.dart](../lib/features/auth/application/signup_profile_input.dart) で覚えておき、ここで使う）、ログイン中のアカウントの ID で読むお客さんのプロフィール（[signed_in_customer_profile_provider.dart](../lib/features/profile/application/signed_in_customer_profile_provider.dart)）、予約の決まりの設定（予約できる期間・予約枠の間隔）・営業時間・休業日と担当者・占有の記録を組み合わせて読む空き枠の判定（[slot_availability_providers.dart](../lib/features/reservation/application/slot_availability_providers.dart)）と、同じ組み合わせを 1 日の分だけ読む、スタッフの予約一覧の空きの枠数・管理者のホームの本日の空きの枠数のもと（[day_slot_sources_provider.dart](../lib/features/reservation/application/day_slot_sources_provider.dart)）、ログイン中のアカウントの ID で読むお客さんの予約一覧（[signed_in_customer_reservations_provider.dart](../lib/features/reservation/application/signed_in_customer_reservations_provider.dart)）、確定の直前の確かめと書き込み（予約に写すお名前は、`profile` のリポジトリでプロフィールを読んで決める）・お客さんとスタッフで共通のキャンセルの手順（お客さんのキャンセルでは、`store_settings` のリポジトリでキャンセル受付期限の設定を読み直す）を持つ予約のサービス（[reservation_service.dart](../lib/features/reservation/application/reservation_service.dart)）、ほかの機能の画面が認証の失効のあとにログアウトするための認証のサービス（[auth_service.dart](../lib/features/auth/application/auth_service.dart)）、プロフィールを保存してから `auth` のリポジトリで表示名にもお名前を書くプロフィールのサービス（[profile_service.dart](../lib/features/profile/application/profile_service.dart)。表示名の書き込みは待たず、失敗しても保存は成功のまま）です。状態管理は、リポジトリ 1 つに 1 回書くだけの処理なら、サービスを通さずにリポジトリを呼びます（技術的な決定 25）。ただし、認証の失効のあとのログアウトは、7 つの画面が同じように行うので、リポジトリを 1 回呼ぶだけですが、認証のサービスにまとめています。予約のキャンセルも、リポジトリ 1 回の書き込みですが、お客さんとスタッフで期限の確かめと期限の近くの拒否の扱いを共通にするため、予約のサービスにまとめています。
- 書き込みは、オフラインのときに保留されて後から送られないよう、すべてトランザクションで行います（技術的な決定 9）。
- スマホ版はストアに出さず、開発者がシミュレータで動かすだけです（技術的な決定 35）。

アプリの中は、機能ごとのフォルダ（`lib/features/` の下）に分け、その中を次の 4 つの層に分けています（技術的な決定 25）。使わない層のフォルダは作りません（`menu` は `application` を持たず、`home` は `domain` と `presentation` だけ、`staff_home` と `staff_reservation` は `presentation` だけ）。

| 層 | 置くもの | 図の役割 |
| --- | --- | --- |
| `presentation` | 画面と、画面の状態を持つコントローラー | 画面・状態管理 |
| `application` | 複数のリポジトリを組み合わせるサービス（`Ref` を受け取るクラス）と、組み合わせて読むプロバイダー（例: ログイン状態と役割、空き枠の判定） | サービス |
| `data` | リポジトリ（Firestore・Firebase Auth を読み書きする具体的なクラス）と、そのプロバイダー、そのリポジトリ 1 つから読むだけのプロバイダー（例: 公開中のメニュー、営業時間、休業日、担当者、スタッフの日付ごとの予約）。インターフェースは作らず、テストの偽物はこのクラスを `implements` する | リポジトリ |
| `domain` | データの型と、純粋なロジック | － |

- 参照は `presentation` → `application` → `data` → `domain` の向きだけです。すぐ下の層を飛ばしてよく（例: 画面が `data` の読み込みのプロバイダーを使う）、この向きなら、ほかの機能のものも参照します。ほかの機能の `presentation` から使うのは画面の部品（widget）だけで、コントローラーと画面の状態は使いません。
- `domain` は Flutter・Firebase・Riverpod を参照しません。Firestore との変換（日時の `Timestamp` など）は、モデルではなくリポジトリのクラス（`data`）に置きます。セキュリティルールも `Timestamp` の型で判定するので、変換をモデルに置くと `domain` が Firestore を知ってしまうためです（技術的な決定 25）。
- この向きと、下の `lib/core/` の決まりは、`lib/` の import を読むテスト（[test/architecture/dependency_rules_test.dart](../test/architecture/dependency_rules_test.dart)）で確かめています（テスト方針 12）。機能のフォルダの中で、4 つの層のどれにも入っていないファイルがあっても失敗します（層の外に置くと、向きを確かめられないため）。

| 機能 | 担当する画面 | 主なファイルの場所 |
| --- | --- | --- |
| ログイン（`auth`） | ようこそ（`/welcome`。ログインしていない人の最初の画面）・ログイン（`/login`）・新規登録（`/signup`。姓・名・セイ・メイ・電話番号・生年月日も入れ、入力の決まりは `profile` の `domain`、入力欄の部品（姓と名を並べる行・エラーの文・生年月日のカレンダーなど。コントローラーや画面の状態は含まない）は `profile` の `presentation` の `profile_form_fields.dart` を使う）。ログイン状態と役割（お客さんかスタッフか）を決める。新規登録の入力は、作ったアカウントの uid と一緒に覚えて、プロフィールを作るところへ渡す（#134 技術的な決定 6） | [lib/features/auth/](../lib/features/auth/) |
| ホーム（`home`） | お客さんのホーム（`/home`。あいさつとお名前・次回のご予約・「予約する」・メニュー・お店の情報。次回のご予約は `reservation` のお客さんの予約一覧から求める。「予約内容を確認」は予約詳細に、「予約する」・メニューの「一覧」はメニュー選択に、お店の情報はお店に進む）とお店（`/shop`。店名・営業時間・定休日・住所・アクセス・駐車場・電話番号と「電話する」「予約する」、地図・院長紹介・院内の様子の欄。アクセス・駐車場の値と地図・院長紹介・院内の様子は、お店の情報を持つまでの仮の表示（#150）。営業時間・休業日は今日〜30 日後の休業日と組み合わせて読み（ホームのお店の情報は毎週の営業時間だけを読む）、最終受付の注記は公開中のメニューのいちばん短い所要時間から求める。`store_settings` の予約の決まりの設定（予約枠の間隔）も読み、間隔が 60 分のとき・読めないときは注記を出さない）。ログインしていない人のお店（`/welcome/shop`）も、同じ本文の部品で作る（下のタブはなく、「予約する」はログイン画面に進む。メニューは読めないので最終受付の注記は出さず、営業時間・休業日を読めないときは ARB の固定の文言を出す）。自分の `data` は持たず、メニューは `menu` の、営業時間・休業日・予約の決まりの設定は `store_settings` の `data` の読み込みを使う。メニューのカードを押すと、予約の流れの状態はさわらず、`/reserve?menuId=<メニューの ID>` に移る（技術的な決定 25） | [lib/features/home/](../lib/features/home/) |
| 予約（`reservation`） | メニュー選択・日時選択・内容の確認・完了（`/reserve` の下）、マイページ（`/mypage`。お名前と会員番号・来店の回数、ご予約中・予約履歴・ログアウト）と予約詳細（`/mypage/reservations/:reservationId`。キャンセルはここで行う）。予約詳細の期限の案内とキャンセルのボタン、内容の確認のキャンセル受付期限の 1 行は、`store_settings` の `data` の予約の決まりの設定の読み込みを使う。予約済みで開始時刻が今と同じか今より前の予約を「来店済み」と表示する判定は `domain` の [reservation_display_status.dart](../lib/features/reservation/domain/reservation_display_status.dart) にあり、画面は時刻を比べない（技術的な決定 6）。マイページの来店の回数は、同じ判定で来店済みの予約を数える `domain` の [visit_count.dart](../lib/features/reservation/domain/visit_count.dart) を使い、マイページがすでに購読している自分の予約から数える（#134 技術的な決定 7。プロフィールには回数を持たない）。メニュー選択は、ほかの画面から入ってきたときに予約の流れを最初からやり直し、`?menuId=` を受け取ったときは、その ID の公開中のメニューを選んで日時選択に置き換えて進む（見つからない・非公開のときはメニュー選択のまま。要件 66） | [lib/features/reservation/](../lib/features/reservation/) |
| 管理者のホーム（`staff_home`） | スタッフの最初の画面（`/staff/home`。本日の日付、本日の予約・今週の予約の件数と本日の空きの枠数、本日のスケジュール（本日の予約済みの予約。「予約一覧」でスタッフの予約一覧に進む）、管理メニューの「営業時間・予約枠」「メニューを登録」（メニュー管理に進む）、右上のログアウト）。自分の `data` は持たず、予約の読み込みは `reservation` の `data` の日付ごとの読み込みを今週の 7 日ぶん（スタッフの予約一覧と同じ購読）、空きの枠数は `reservation` の `application` の今日の空きの予約枠を数えるもと（休業日はお店の画面と同じ購読）と、`store_settings` の予約の決まりの設定（当日予約の締切・予約枠の間隔）を使う。本日・今週の件数・空きの数え方・来店済みの判定は `reservation` の `domain` の関数を使う。`staff_reservation` の `presentation` からは、予約の行の部品だけを使う | [lib/features/staff_home/](../lib/features/staff_home/) |
| スタッフの予約一覧（`staff_reservation`） | スタッフの予約一覧（`/staff/reservations`。週（月曜〜日曜）の日付の切り替えと日ごとの件数・「休」、状態での絞り込み、選んだ日の件数と空きの枠数、予約のカードとキャンセル）。自分の `data` は持たず、予約の読み込みは `reservation` の `data` の日付ごとの読み込みを週の 7 日ぶん、「休」は `store_settings` の `data` の営業時間と週の休業日を、空きの枠数は `reservation` の `application` の 1 日の空き時間のもとを、キャンセルは `reservation` の `application` の予約のサービスを使う。件数・週の範囲・空きの数え方・来店済みの判定は `reservation` の `domain` の関数を使う。`reservation` の `presentation` からは、画面の部品（確認のダイアログ・状態の印）だけを使う | [lib/features/staff_reservation/](../lib/features/staff_reservation/) |
| 店舗の設定（`store_settings`） | 営業時間・休業日・予約の決まり（予約枠の間隔・予約を受け付ける期間・当日予約の締切・キャンセル受付期限）を 1 画面で直す営業時間・予約枠（`/staff/schedule`。スタッフの下のタブの「店舗」と、管理者のホームの管理メニューから開き、戻るで管理者のホームに戻る。古い `/staff/settings`・`/staff/settings/hours`・`/staff/settings/closed-days` はここに移す） | [lib/features/store_settings/](../lib/features/store_settings/) |
| プロフィール（`profile`） | プロフィール編集（`/mypage/profile`。マイページの「プロフィール編集」から開く）。お客さんのプロフィール（`stores/{storeId}/customers/{uid}`）と次の会員番号（`counters/memberNumber`）の読み書き（`data`）、プロフィール・お名前の作り方（姓と名を全角スペースでつなぐ）・会員番号の 6 桁の表示・お試しのお客さんと入力が手元にないときの作り方・入力の決まり（姓・名・セイ・メイ・電話番号・生年月日・お身体について。アカウント登録と同じ）（`domain`）、ログイン中のお客さんのプロフィールとお名前・プロフィールの保存（`application`）。ホーム・マイページ・予約の確認・予約のサービスは、ここのお名前を使う。プロフィールを作るのは `auth` のログイン状態と役割を決めるところ 1 か所だけ（#134 技術的な決定 5〜7）。編集の画面は、保存していない入力があるとき、下のタブで離れる前に確かめる（`lib/core/widgets/leave_guard.dart`。#134 技術的な決定 8） | [lib/features/profile/](../lib/features/profile/) |
| メニュー（`menu`） | スタッフのメニュー管理（`/staff/menus`）と、メニュー登録（追加・編集・削除。`/staff/menus/new`・`/staff/menus/:menuId`。古い `/staff/settings/menus` の下はここに移す） | [lib/features/menu/](../lib/features/menu/) |

- 機能をまたぐもの（ルーター・時計・Firebase の書き込みの失敗の変換・セキュリティルールの `isText` と同じ文字列の確かめ・共通の部品・テーマ）は [lib/core/](../lib/core/) に置いています（技術的な決定 24）。`lib/core/` は機能を参照しません。ただしルーティング（`lib/core/routing/`）だけは、各機能の画面と、ログイン状態・役割を決めるための `auth` を参照します。あわせてルーティングは、行き先の判定（予約の流れの進み具合）と、ログアウト・別の人のログイン・「予約する」タブでの予約の流れのやり直しのために、`reservation` の予約の流れの状態（`reservationFlowProvider`）と確定のコントローラー（`reservationConfirmControllerProvider`）も参照します。ログインしていない人のお店の画面で営業時間・休業日を読めなかったとき、その失敗をログインのあとのホーム・お店に引き継がないよう、ログインしていない状態からログインしたときに `store_settings` の営業時間・休業日のプロバイダー（`businessHoursProvider`・`closedDatesBetweenProvider`）も読み直させます（技術的な決定 24 の例外。[app_router.dart](../lib/core/routing/app_router.dart)）。`lib/` の直下の起動のファイル（`main.dart`・`app.dart`・`app_container.dart`）は、すべての機能を参照します。
- ホームは、お客さんの最初の画面として #33 で足した機能です（技術的な決定 24）。

使っている主なパッケージ:

- 状態管理: Riverpod（コード生成）。技術的な決定 26
- 画面の移動と、役割による振り分け: go_router。技術的な決定 28
- データの型: freezed。技術的な決定 27

### 作って届けるまでの構成

この図で分かること: コードは PR と CI を通って `main` に入り、本番への反映は開発者が手元から手動で行うこと。毎日のリセットだけは、GitHub Actions の定期実行が鍵ファイルなしで本番に接続して行うこと。

```mermaid
flowchart LR
    subgraph Local["開発者の手元"]
        Code["コード"]
        Emulator["エミュレータ<br/>Auth・Firestore"]
        DevScripts["開発者用スクリプト<br/>初期データの投入・リセット<br/>スタッフの役割の付与・解除"]
        FontScript["開発者用スクリプト<br/>同梱のフォントのサブセットを作る"]
        AppIconScript["開発者用スクリプト<br/>アプリのアイコンと起動画面の画像を作る"]
        ScreenshotScript["開発者用スクリプト<br/>README のスクリーンショットを撮る"]
        Deploy["手動の firebase deploy<br/>Web 版／ルールとインデックス"]
    end

    subgraph GitHub["GitHub"]
        PR["プルリクエスト"]
        CI["CI のジョブ<br/>check: デザイン案の生成結果の確かめ・静的解析・テスト・Web 版のビルド<br/>firebase: スクリプトの型の検査・ルールとスクリプトのテスト<br/>integration: 統合テスト"]
        Main["main"]
        Badge["coverage-badge<br/>カバー率のバッジを書く"]
        subgraph Actions["GitHub Actions の定期実行（毎日 0:17 日本時間）"]
            ResetScript["リセットのスクリプト<br/>（初期データの投入・リセットと同じもの）"]
        end
        NoAutoDeploy["※ CI から自動ではデプロイしない"]
    end

    GoogleCloud["Google Cloud<br/>Workload Identity 連携"]
    GoogleFonts["google/fonts<br/>（GitHub のリポジトリ）"]

    subgraph Production["Firebase（本番）"]
        Hosting["Hosting"]
        Rules["セキュリティルール・インデックス"]
        Auth["Auth"]
        Firestore["Firestore"]
    end

    Code -- "動かして確かめる" --> Emulator
    DevScripts -- "ふだんはエミュレータに" --> Emulator
    GoogleFonts -- "決まったコミットのフォントを取る" --> FontScript
    FontScript -- "使う文字に絞って assets/fonts/ に書く" --> Code
    AppIconScript -- "デザイン案から作り、ios/・android/・web/ に書く" --> Code
    ScreenshotScript -- "テストの偽物のデータで撮り、docs/screenshots/ に書く" --> Code
    Code -- "プッシュ" --> PR
    PR --> CI
    CI -- "通ったらスカッシュマージ" --> Main
    Main -- "プッシュのとき" --> Badge
    Main -- "マージのあと、手元で" --> Deploy
    Deploy -- "Web 版" --> Hosting
    Deploy -- "ルールとインデックス" --> Rules

    Actions -- "鍵ファイルなしで認証する" --> GoogleCloud
    ResetScript -- "アカウントを作り直す・消す" --> Auth
    ResetScript -- "店舗のデータを初期状態に戻す" --> Firestore
    DevScripts -. "本番を指定したときだけ" .-> Auth
    DevScripts -. "本番を指定したときだけ" .-> Firestore
```

- 本番への反映（Web 版と、ルール・インデックス）は、開発者が手元で手動で行います（技術的な決定 36）。手順は [operations.md](operations.md) にあります。
- 公開中のデモを置き換えずに、Hosting のプレビュー用 URL（7 日間有効）に公開する `make preview` もあります。図では省いています。
- CI の `firebase`・`integration` のジョブは、ジョブの中でエミュレータを起動して確かめます。本物の Firebase には接続しません。
- フォントのサブセットを作るスクリプト（`python3 tool/fonts/subset_fonts.py`）は、フォントを変えるときや、文言に新しい文字を足したときだけ手元で実行し、できたファイル（`assets/fonts/`）をコミットします。アプリは実行時にフォントを取りに行きません（#87 技術的な決定 2）。ARB の文字がフォントにないときは、テスト（`test/core/theme/app_fonts_test.dart`）が失敗します。
- アプリのアイコンと起動画面の画像を作るスクリプト（`sh tool/app_icon/regenerate.sh`）は、デザイン案のアイコン（`docs/design/AppIcon.dc.html` の A 案）・スプラッシュ（`docs/design/Main.dc.html`）を変えるときだけ手元で実行し、できたファイル（`ios/`・`android/`・`web/` の画像と設定）をコミットします。デザイン案の寸法・色から元画像を作り（`tool/app_icon/generate.py`）、`flutter_launcher_icons` と `flutter_native_splash` で各プラットフォームの画像にします。この 2 つのツールは、アプリの依存に入れると開発用の依存の版が下がるので、`tool/app_icon/pubspec.yaml` で版を固定しています（#91）。Web の起動画面は `web/index.html` に手で書いてあり、読み込み中と分かるよう、下の 3 つの点だけを CSS で描いて順に明るくしています。Android 12 からの起動画面は、OS の決まりで中央のロゴしか出せず、店名などの文字は出ません。
- デザイン案と画面遷移図を生成するスクリプト（`node tool/design_preview/build.mjs`）は、デザイン案（`docs/design/`）か画面のつながりを変えるときに手元で実行し、できたファイル（`docs/client/design/`・`docs/client/screen-flow.html`・`docs/screen-flow.md`）をコミットします。続けて、画面遷移図の画像を撮るスクリプト（`node tool/design_preview/capture.mjs`・`make capture-design`）でヘッドレスの Chrome から `docs/screen-flow/` の PNG を撮り直し、一緒にコミットします。CI の `check` ジョブは `make check-design` で、生成結果が元データと一致しているかと、画像がそろっているかを確かめます（画像の中身は比べません）。
- README のスクリーンショットを撮るスクリプト（`make screenshots`）は、アプリの見た目を変えたときに手元（Mac）で実行し、できた画像（`docs/screenshots/`）をコミットします。テストの偽物のリポジトリでアプリを起動して撮るので、エミュレータも本番も使いません。文字の描かれ方が OS で違うので、CI では実行しません。
- 開発者用スクリプトは、ふだんはエミュレータに向けて実行します。本番を指定したときは、鍵ファイルではなく、開発者の Google アカウントの認証情報で接続します（技術的な決定 14・20）。
- 毎日のリセットは、Workload Identity 連携で、GitHub の ID トークンを短時間だけ有効な認証情報に替えて接続します（技術的な決定 22）。順番は、下の[毎日のリセット](#毎日のリセット)のシーケンス図にあります。

関係するコード: [.github/workflows/ci.yml](../.github/workflows/ci.yml)（CI のジョブ）・[.github/workflows/reset-demo.yml](../.github/workflows/reset-demo.yml)（定期実行）・[Makefile](../Makefile)（`make emulators`・`make seed`・`make staff-role`・`make deploy-web`・`make deploy-rules`）・[tool/firebase/src/](../tool/firebase/src/)（開発者用スクリプト）・[tool/fonts/](../tool/fonts/)（同梱のフォントのサブセットを作るスクリプト）・[tool/app_icon/](../tool/app_icon/)（アプリのアイコンと起動画面の画像を作るスクリプト）・[tool/design_preview/](../tool/design_preview/)（デザイン案と画面遷移図を生成し、画面遷移図の画像を撮るスクリプト）・[tool/screenshots/](../tool/screenshots/)（README のスクリーンショットを撮るスクリプト）

## 3. データモデル

Firestore のデータは、すべて `stores/{storeId}` の下に置きます。MVP では店舗は固定の 1 件（`demo-store`）です（技術的な決定 1）。パスと項目は技術的な決定 47〜49 に従います。

### コレクションどうしの関係

```mermaid
erDiagram
    store["店舗"] {
        string storeId PK "demo-store"
    }
    member["メンバー"] {
        string uid PK "アカウントの ID"
    }
    staffMember["担当者"] {
        string staffMemberId PK
    }
    slot["占有の記録"] {
        string slotId PK "開始時刻の Unix 時間の秒数"
        string reservationId FK "予約"
    }
    menu["メニュー"] {
        string menuId PK
    }
    businessHours["営業時間"] {
        string id PK "businessHours の 1 件だけ"
    }
    bookingRules["予約の決まりの設定"] {
        string id PK "bookingRules の 1 件だけ"
    }
    dateOverride["休業日"] {
        string date PK "日本時間の日付 yyyy-MM-dd"
    }
    customer["お客さんのプロフィール"] {
        string uid PK "アカウントの ID"
        number memberNumber "会員番号"
    }
    counter["次の会員番号"] {
        string id PK "memberNumber の 1 件だけ"
        number next
    }
    reservation["予約"] {
        string reservationId PK
        string staffMemberId FK "担当者"
        string menuId FK "メニュー"
        string customerUid "お客さんのアカウントの ID"
    }

    store ||--o{ member : "スタッフの役割"
    store ||--o{ staffMember : "持つ"
    store ||--o{ menu : "持つ"
    store ||--o| businessHours : "持つ"
    store ||--o| bookingRules : "持つ"
    store ||--o{ dateOverride : "持つ"
    store ||--o{ reservation : "持つ"
    store ||--o{ customer : "お客さんごとに 1 件"
    store ||--o| counter : "持つ"
    counter ||--o{ customer : "会員番号を付ける"
    staffMember ||--o{ slot : "30 分ごとに持つ"
    staffMember ||--o{ reservation : "担当する"
    menu ||--o{ reservation : "予約される"
    reservation ||--o{ slot : "時間を占有する"
```

- 予約は担当者の下ではなく、店舗の下に置きます（技術的な決定 47）。
- 占有の記録は、予約が占有する時間を 30 分ずつに分けたものです。担当者の下に置き、ID を開始時刻にして、同じ担当者の同じ時間に 1 件しか存在できないようにします（技術的な決定 3・48）。キャンセルした予約の占有の記録は消します（技術的な決定 4）。
- お客さんのプロフィールは、お客さん 1 人に 1 件、`customers/{uid}` に持ちます（#134 技術的な決定 1）。予約は、プロフィールを参照せず、予約した時点のお客さんのお名前（プロフィールの姓と名）を写して持ちます（技術的な決定 49、#134 要件 5）。メニューの名前・料金も、予約に写して持ちます。

### コレクションごとの項目と、誰が読める・書けるか

- 型は Firestore の型で書きます。型の出どころは、技術的な決定 47〜49、[firestore.rules](../firestore.rules) の型の確かめ、初期データを書く開発者用スクリプト（[tool/firebase/src/](../tool/firebase/src/)）です。
- 「誰が読める」「誰が書ける」は、[firestore.rules](../firestore.rules) にあるルールだけを書いています。ここにないパスは、アプリからは読むことも書くこともできません。
- 文字数などの入力値の細かい制限は、ここには書きません。[firestore.rules](../firestore.rules) を見てください。
- 開発者用スクリプト（Admin SDK）は、ルールに関係なくすべてを読み書きします（初期データの投入・リセット・スタッフの役割の付与。技術的な決定 19）。

#### 店舗 `stores/{storeId}`（アプリでの実装: なし。開発者用スクリプトが書く）

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `name` | string | 店舗名 |

| 誰が読める | 誰が書ける |
| --- | --- |
| ログイン済みの人（1 件ずつの読み取りだけ） | アプリからは書けない |

#### メンバー `stores/{storeId}/members/{uid}`（アプリでの実装: [member_repository.dart](../lib/features/auth/data/member_repository.dart)。読むだけ）

ID はアカウント（Firebase Auth）の ID です。ドキュメントがあり `role` が `staff` のときにスタッフとして扱い、それ以外（ドキュメントがないときを含む）はお客さんとして扱います（技術的な決定 10）。アプリは、サーバーから読んだ結果だけで役割を決めます（オフラインのときに端末のキャッシュから流れる結果は使いません）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `role` | string | `staff` |

| 誰が読める | 誰が書ける |
| --- | --- |
| 本人（自分のドキュメントだけ） | アプリからは書けない |

#### お客さんのプロフィール `stores/{storeId}/customers/{uid}`（アプリでの実装: [profile_repository.dart](../lib/features/profile/data/profile_repository.dart)。作成・購読・プロフィール編集での保存）

ID はアカウント（Firebase Auth）の ID です（#134 技術的な決定 1）。お客さんがログインしたあと、ログイン状態と役割を決めるところ（[app_session_provider.dart](../lib/features/auth/application/app_session_provider.dart)）が、次の会員番号とこのドキュメントを 1 回の `runTransaction` で読み、なければ次の会員番号の `next` で作って `next` を 1 つ進めます。すでにあれば何も書きません（#134 要件 8・27）。トランザクションの読み込みはサーバーから読むので、オフラインのときに端末のキャッシュから流れる「ドキュメントなし」で作ることはありません（#134 技術的な決定 5）。作ったあとは購読し、サーバーでドキュメントがなくなったとき（毎日のリセットで消えたなど）は読み込みの失敗として扱い、作り直しません（#134 要件 31）。プロフィール編集（[profile_edit_page.dart](../lib/features/profile/presentation/profile_edit_page.dart)）で保存するときは、`memberNumber`・`createdAt` を除く項目と `updatedAt`（サーバーの時刻）だけを、トランザクションの `update` で書き換えます。トランザクションの中で先に読み、ドキュメントがないとき（毎日のリセットで消えたなど）は書かずに通信の失敗にします。ないドキュメントへの `update` はルールに `permission-denied` で拒まれ、アプリでは認証の失効（ログアウト）として扱われてしまうためです（#134 要件 39、PR #141 のレビュー）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `memberNumber` | number | 会員番号。店舗の中で 1 から順に付き、変わらない。画面では 6 桁に 0 で埋めて出す（例: 000001） |
| `lastName` | string | 姓（1〜20 文字） |
| `firstName` | string | 名（0〜20 文字。入力が手元にないときに作ったものは空の文字列） |
| `lastNameKana` | string | セイ（全角カタカナか空の文字列） |
| `firstNameKana` | string | メイ（全角カタカナか空の文字列） |
| `phoneNumber` | string | 電話番号。数字だけの 0 で始まる 10・11 桁か空の文字列 |
| `birthDate` | string または null | 生年月日（`"yyyy-MM-dd"`） |
| `bodyNote` | string | お身体について（500 文字まで。空の文字列もある） |
| `createdAt` | timestamp | 作った時刻（サーバーの時刻） |
| `updatedAt` | timestamp | 最後に保存した時刻（サーバーの時刻） |

| 誰が読める | 誰が書ける |
| --- | --- |
| 本人<br>その店舗のスタッフ | 作成: 本人だけ。`memberNumber` が書く前の次の会員番号の `next`（ないときは 1）と同じで、同じ書き込みで `next` がちょうど 1 つ進むこと、`createdAt`・`updatedAt` がサーバーの時刻であること<br>変更: 本人だけ。`memberNumber`・`createdAt` は変えられない。`updatedAt` はサーバーの時刻<br>各項目は上の表の形と長さに合うものだけ（生年月日は形と 1900-01-01 以降だけを確かめ、「今日まで」はアプリだけで確かめる）<br>削除: できない |

#### 次の会員番号 `stores/{storeId}/counters/memberNumber`（アプリでの実装: [profile_repository.dart](../lib/features/profile/data/profile_repository.dart)。プロフィールの作成と一緒に読み書き）

ドキュメントがないときは `next` を 1 として扱います（#134 技術的な決定 2）。毎日のリセットで消えるので、会員番号は 000001 からやり直します（#134 要件 43）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `next` | number | 次に作るプロフィールに付ける会員番号 |

| 誰が読める | 誰が書ける |
| --- | --- |
| ログイン済みの人 | 作成・変更: ログイン済みの人が、自分のプロフィールを作るのと同じ書き込みで `next` を 1 つ進めることだけ（書く前に自分のプロフィールがないこと、書いたあとの自分のプロフィールの `memberNumber` が書く前の `next` と同じこと）<br>削除: できない |

#### 担当者 `stores/{storeId}/staffMembers/{staffMemberId}`（アプリでの実装: [availability_repository.dart](../lib/features/reservation/data/availability_repository.dart)。読むだけ）

MVP では 1 人だけです（技術的な決定 54）。アプリは `isActive` が true の担当者を ID の順で読み、先頭の 1 人を予約の担当者にします（お客さんは担当者を選びません。要件 15）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `displayName` | string | 表示名 |
| `isActive` | boolean | 予約の対象にするか |

| 誰が読める | 誰が書ける |
| --- | --- |
| ログイン済みの人 | 作成・変更: その店舗のスタッフ<br>削除: できない（予約と占有の記録が参照するため、`isActive` を false にする） |

#### 占有の記録 `stores/{storeId}/staffMembers/{staffMemberId}/slots/{slotId}`（アプリでの実装: [availability_repository.dart](../lib/features/reservation/data/availability_repository.dart) が読む。[reservation_repository.dart](../lib/features/reservation/data/reservation_repository.dart) が予約と一緒に作り、キャンセルと一緒に消す）

ID は、その 30 分の開始時刻を Unix 時間の秒数で表した文字列です（技術的な決定 48）。お客さんの名前などは入れません（技術的な決定 5）。日時選択は、表に出す範囲（今日〜予約を受け付ける期間の最後の日。予約できる期間は予約の決まりの設定から求め、既定は翌日〜今日の 30 日後、当日予約を受け付けるときは今日から。受け付けないときも、今日の空き具合を電話の印で出すために今日から読む。[booking_period.dart](../lib/features/reservation/domain/booking_period.dart) の `shownRange`）の分を `startAt` の範囲でまとめて購読し、空き枠を計算します（組み合わせは [slot_availability_providers.dart](../lib/features/reservation/application/slot_availability_providers.dart)、計算は [slot_availability.dart](../lib/features/reservation/domain/slot_availability.dart)）。管理者のホームは、今日（日本時間の 0:00〜翌日の 0:00）の分を同じ読み方で購読し、メニューを選ばずに、予約枠の間隔（予約の決まりの設定）で並ぶ予約枠ごとに、開始からの 30 分に占有の記録がないものを本日の空きの枠数として数えます（組み合わせは [day_slot_sources_provider.dart](../lib/features/reservation/application/day_slot_sources_provider.dart)、計算は [open_slots.dart](../lib/features/reservation/domain/open_slots.dart)、#87 要件 28）。スタッフの予約一覧も、選んだ日の分を同じ読み方で購読し、その日の空きの枠数を数えます（今日は今より後の予約枠だけ、今日より前の日は 0。予約枠の間隔によらず 30 分ごとに数える）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `startAt` | timestamp | 30 分の開始時刻 |
| `reservationId` | string | この時間を占有する予約の ID |

| 誰が読める | 誰が書ける |
| --- | --- |
| ログイン済みの人 | 作成: 予約本体と同じ書き込みの中でだけ。予約の持ち主がログイン中のアカウントで、パスの担当者が予約の `staffMemberId` と同じで、時刻がその予約の占有する時間の中の 30 分の区切りにあるとき（技術的な決定 51）<br>更新: できない<br>削除: 予約本体のキャンセルと同じ書き込みの中でだけ。記録が指す予約がその書き込みで「予約済み」から「キャンセル済み」になり、パスの担当者が予約の `staffMemberId` と同じで、消す人がその予約の持ち主かその店舗のスタッフのとき（技術的な決定 51） |

#### メニュー `stores/{storeId}/menus/{menuId}`（アプリでの実装: [menu_repository.dart](../lib/features/menu/data/menu_repository.dart)。読み書き）

アプリは `createdAt` の順に全件を読み、`isPublished` が true のものだけをお客さんに出します（`where` と `orderBy` を別の項目にかけると複合インデックスが要るため、絞り込みは読んだあとに行います）。スタッフのメニュー管理には、非公開のものも含めてすべてを出します。

スタッフのメニューの追加・編集は、1 回のトランザクションで、メニューを読んでから書きます（技術的な決定 9）。追加の画面は、開いたときに ID を 1 回だけ決め（自動で振られる ID と同じ形）、保存のやり直しでも同じ ID に書きます。時間切れで失敗と出たのに実は届いていたときに、同じメニューが 2 つできないようにするためです。メニューがなければ `createdAt` をサーバーの時刻にして作り、あれば `createdAt` を読んだ値のまま、ドキュメントを丸ごと書き換えます（ルールが許さない項目と、前の版の `imageKey` は消えます）。

スタッフはメニューを削除できます（#99）。予約はメニューの名前・所要時間・料金を写して持つので、メニューを消しても、これまでの予約の表示は変わりません。予約の確定の直前にメニューを読み直すので、選んでいたメニューが消えていたときは、メニューが変わったものとして扱います。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `name` | string | メニューの名前 |
| `durationMinutes` | number | 所要時間（分）。30・60・90・120 のどれか |
| `priceYen` | number | 料金（円、税込） |
| `isPublished` | boolean | 公開中か。非公開のメニューはお客さんに表示しない |
| `createdAt` | timestamp | 追加した日時。並び順に使う |
| `imageKey` | string（任意） | 前の版の同梱の画像の種類（`full_body`・`shoulder_neck`・`lower_back`・`legs`・`stretch`）。同梱の画像は #99 でやめ、アプリは読まず、書かない（保存すると消える。毎日のリセットでも消える）。画面には、デザイン案と同じ「画像」の枠を出す。前の版のアプリが残っていても書き込みを拒まないよう、ルールはこの 5 つの値だけを受け付ける |

| 誰が読める | 誰が書ける |
| --- | --- |
| ログイン済みの人（非公開のメニューも読める。画面に出さないのはアプリの側で行う） | 作成: その店舗のスタッフ。ID が英数字・`_`・`-` の 40 文字まで（自動で振られる ID が収まる形）で、`createdAt` がサーバーの時刻のもの<br>変更: その店舗のスタッフ。`createdAt` を変えないもの<br>どちらも、項目は上の表のものだけで、`name` は空でない 30 文字まで、`durationMinutes` は 30・60・90・120 のどれか、`priceYen` は 0 以上の整数、`imageKey`（前の版のアプリが書くもの）は 5 つの値のどれか<br>削除: その店舗のスタッフ |

#### 営業時間 `stores/{storeId}/settings/businessHours`（アプリでの実装: [store_settings_repository.dart](../lib/features/store_settings/data/store_settings_repository.dart)。読み書き）

曜日ごとの営業時間を、1 つのドキュメントに持ちます。ドキュメントがないとき、または曜日の項目がないときは、アプリはその曜日を定休日として扱います。ただし、通信できず端末のキャッシュにもないとき（Firestore がキャッシュから「ドキュメントなし」を流したとき）は、定休日にせず、読めなかったことにします（ログインしていない人のお店の画面は固定の文言、ほかの画面はエラーと再試行。[store_settings_repository.dart](../lib/features/store_settings/data/store_settings_repository.dart) の `businessHoursFromSnapshot`）。スタッフの営業時間・予約枠の画面は、「保存する」で月〜日のすべて（定休日の曜日も時刻を持つ）を、1 回のトランザクションでまとめて書きます（技術的な決定 9）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `monday`〜`sunday` | map | 曜日ごとの営業時間。中身は次の 3 項目 |
| `<曜日>.isOpen` | boolean | 営業するか（false なら定休日） |
| `<曜日>.openTime` | string | 開始時刻（`"10:00"` の形。営業する曜日は 30 分単位） |
| `<曜日>.closeTime` | string | 終了時刻（`"19:00"` の形。営業する曜日は 30 分単位で、開始時刻より後） |

| 誰が読める | 誰が書ける |
| --- | --- |
| 誰でも（ログインしていない人も。ログインしていない人のお店の画面に出すため。#87 要件 25） | 作成・変更: その店舗のスタッフ（月〜日のすべてがそろい、各曜日の時刻が `"HH:mm"` の形のものだけ。営業する曜日は、時刻が 30 分単位で、終了が開始より後）<br>削除: できない |

#### 予約の決まりの設定 `stores/{storeId}/settings/bookingRules`（アプリでの実装: [store_settings_repository.dart](../lib/features/store_settings/data/store_settings_repository.dart)。読み書き）

予約の決まり（予約枠の間隔・予約を受け付ける期間・当日予約の締切・キャンセル受付期限）を、1 つのドキュメントに持ちます（#112 技術的な決定 1）。スタッフの営業時間・予約枠の画面の「予約枠の設定」で、行を選んだときにすぐ、4 つの項目をまとめて 1 回のトランザクションで書きます。ドキュメントや項目がないとき、値が選択肢の外のときは、アプリもルールも既定の値（下の表の「既定」）として扱います。既定の値は、設定を一度も触らない店舗の今までの決まりと同じです。ただし、購読がまだサーバーの結果を受け取っていないうちに、キャッシュから「ドキュメントなし」が流れたとき（通信できず、端末のキャッシュにもない）は、営業時間と同じく既定の値にせず、読めなかったことにします（お客さんの画面は再試行を出す。#112 要件 20）。一度サーバーの結果を受け取った購読では、そのあと通信が切れてキャッシュから「ドキュメントなし」が流れても、既定の値のまま出し続けます。設定は「ドキュメントなし」がふつうの状態なので、表示したあとに読み込みの失敗に替えないためです（[store_settings_repository.dart](../lib/features/store_settings/data/store_settings_repository.dart) の `bookingRulesFromSnapshots`）。キャンセルの直前の 1 回の読み込み（`fetchBookingRules`）は、Firestore の失敗・10 秒の時間切れ・キャッシュにもないときを、どれも読めなかったこと（`BookingRulesUnavailableException`）にします。スタッフの画面では 4 つとも選べます（予約枠の間隔は切り替えのボタン、ほかの 3 つは行を押して開く選択肢）。どれかを選ぶと、選んだ項目だけを差し替え、ほかの項目は今の値のまま一緒に書きます。予約枠の間隔は、予約枠の並び（お客さんの日時選択の表の時刻の行と空き枠の判定、管理者のホームの本日の空きの枠数。[slot_availability.dart](../lib/features/reservation/domain/slot_availability.dart) の `slotStartsBetween`）と、お客さんのお店の画面の最終受付の注記（間隔が 60 分のときは出さない。[last_reception.dart](../lib/features/home/domain/last_reception.dart)、#132）だけに使い、占有の記録の 30 分・メニューの所要時間・ルールは変えません。間隔を変える前に入った、新しい間隔の予約枠に当たらない予約も、そのまま残り、占有の記録で時間を押さえ続けます（#112 要件 14）。予約を受け付ける期間と当日予約の締切は、お客さんの日時選択の表（予約できる期間、[booking_period.dart](../lib/features/reservation/domain/booking_period.dart)）、確定の直前の確かめ（予約のサービスが 1 回読み直す）、管理者のホームの本日の空きの枠数（締切を過ぎた予約枠を数えない）に使います。キャンセル受付期限は、お客さんの予約詳細の期限の案内とキャンセルのボタン、確認の画面の 1 行、キャンセルの直前の確かめ（予約のサービスが 1 回読み直す）に使います。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `slotIntervalMinutes` | number | 予約枠の間隔（分）。`30`・`60`。既定は `30` |
| `bookingDaysAhead` | number | 予約を受け付ける期間（今日から何日後の日まで）。`14`・`30`・`60`・`90`。既定は `30` |
| `sameDayCutoffHours` | number または null | 当日予約の締切（開始の何時間前まで）。`1`・`2`・`3`・`6`。`null` は当日の予約を受け付けない（既定） |
| `customerCancelDeadlineHour` | number | キャンセル受付期限（予約日の前日の何時まで。日本時間）。`12`・`15`・`18`・`21`・`24`。`24` は予約日の 0:00。既定は `24` |

| 誰が読める | 誰が書ける |
| --- | --- |
| ログインしている人（お客さん・スタッフ） | 作成・変更: その店舗のスタッフ（4 つの項目がそろい、どれも選択肢の値のものだけ）<br>削除: できない |

#### 休業日 `stores/{storeId}/dateOverrides/{yyyy-MM-dd}`（アプリでの実装: [store_settings_repository.dart](../lib/features/store_settings/data/store_settings_repository.dart)。読み書き）

ID は日本時間の日付です。日時選択は表に出す週の分（今日から。予約できる期間（予約の決まりの設定から求める）の最後の日を含む週の終わりまで。`BookingPeriod.shownRange` と `BookingWeek.lastShownDateOf`）を、お店（ログインしていない人のお店を含む）は今日〜今日の 30 日後の分を（管理者のホームの本日の空きの枠数も同じ購読を使います）、スタッフの営業時間・予約枠の画面は今日以降の分を、スタッフの予約一覧は選んだ日を含む週（月曜〜日曜）の分を、`date` の範囲で購読します。将来「特定の日だけ営業時間を変える」ときは、同じドキュメントに項目を足します（技術的な決定 47）。スタッフの営業時間・予約枠の画面は、休業日を 1 日ずつ、押したときに 1 回のトランザクションで追加・削除します。過去の日付（日本時間の今日より前）を追加できないことは、アプリとルールの両方で確かめます。ルールは、端末の時計とサーバーの時刻のずれで拒否しないよう、1 時間前の時刻の日付を「今日」とします（日本時間の 0:00〜1:00 は前日も追加できます）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `date` | string | 日本時間の日付。ID と同じ文字列 |
| `isClosed` | boolean | 休業日か。MVP では常に `true` |

| 誰が読める | 誰が書ける |
| --- | --- |
| 誰でも（ログインしていない人も。ログインしていない人のお店の画面の臨時休業に出すため。#87 要件 25） | 作成・変更: その店舗のスタッフ（ID が存在する日付の `yyyy-MM-dd` の形で日本時間の今日（1 時間の余裕あり）以降、`date` が ID と同じ、`isClosed` が `true` のものだけ）<br>削除: その店舗のスタッフ（過ぎた休業日も削除できる） |

#### 予約 `stores/{storeId}/reservations/{reservationId}`（アプリでの実装: [reservation_repository.dart](../lib/features/reservation/data/reservation_repository.dart) が作成・キャンセルと、お客さんの自分の予約の読み込み（確定の前の数え上げとマイページ・予約詳細）、スタッフの予約一覧の日付ごとの読み込み、スタッフの設定の保存の前の数え上げを行う）

予約 ID はアプリが `doc().id` で先に決め、予約本体と所要時間ぶんの占有の記録を 1 回の `runTransaction` で書きます（技術的な決定 4・56）。トランザクションの中で占有の記録がすでにあれば、何も書かずに「枠の競合」にします。ただし、占有の記録がすべて同じ予約 ID を指しているときは、前の確定（15 秒のタイムアウトのあとに成立したもの）でできた予約なので、何も書かずに成功とします。同じ内容で確定し直すときは同じ ID で送るので、予約は 2 件になりません。

マイページと予約詳細は、`customerUid` が自分のものを、キャンセル済み・過去のものも含めてすべて購読します（1 つの項目の条件なので、複合インデックスは使いません）。「ご予約中」（これからの予約。予約済みで、開始時刻が今より後）と「予約履歴」（来店済みとキャンセル済み）に分けて並べるのは、アプリが行います（[customer_reservation_list.dart](../lib/features/reservation/domain/customer_reservation_list.dart)）。予約詳細は、この購読の中から URL の ID の予約を探し、なければ（ない ID・ほかの人の予約の ID）「予約が見つかりません」を出します（技術的な決定 8）。

スタッフの予約一覧は、選んだ日（日本時間）の 0:00 から翌日の 0:00 より前までに `startAt` がある予約を、担当者・お客さんをまたいで、キャンセル済みのものも含めて、`startAt` の順に 1 回のクエリで購読します（技術的な決定 47。範囲の条件と並べ替えが `startAt` だけなので、複合インデックスは使いません。範囲は [reservation_day_range.dart](../lib/features/reservation/domain/reservation_day_range.dart)）。週の日付の切り替えの日ごとの件数のために、選んだ日を含む週（月曜〜日曜）の 7 日を、この日付ごとのクエリで 1 日ずつ購読します（新しいクエリは足していません）。件数は予約済みの予約（来店済みを含み、キャンセル済みは数えない）で、[reservation_counts.dart](../lib/features/reservation/domain/reservation_counts.dart) の `bookedReservationCount` で数えます。予約に写した `customerName` をお名前として出します（技術的な決定 49）。「キャンセル」を出すのは「これからの予約」（予約済みで、開始時刻が今より後）だけで、当日の予約にも出します（[cancellation_deadline.dart](../lib/features/reservation/domain/cancellation_deadline.dart) の `canStaffCancel`）。

確定の直前に、アプリは次のものを同時に読みます。

- メニュー: 名前・所要時間・料金が選んだときと同じで、公開中かを確かめる。
- 自分の「これからの予約」: `customerUid`・`status`・`startAt` の複合インデックスを使い、4 件まで読んで、同時 3 件の上限を数える（技術的な決定 7）。
- 予約を受け付ける担当者。
- 予約の決まりの設定: 予約できる期間の中かを確かめる（#112 要件 11）。
- 自分のプロフィール: 予約に写すお名前（姓と名）を決める。読めない（ドキュメントがなくなったときを含む）ときは、空のお名前で書かずに確定を失敗にする（#134 要件 4・31）。

スタッフが営業時間を保存する前と、休業日を追加する前には、店舗の設定のサービス（[settings_impact_service.dart](../lib/features/store_settings/application/settings_impact_service.dart)）が、`status` が `booked` の予約を、`status`・`endAt` の複合インデックスで担当者をまたいでサーバーから読みます（技術的な決定 47）。営業時間の保存では `endAt` が今より後のものを、休業日の追加では `endAt` がその日の 0:00（今日なら今）より後で翌々日の 0:00 より前のものを読みます。あわせて、いま保存されている営業時間と今日以降の休業日を読みます（こちらは購読の最初の値を使うので、キャッシュから届くことがあります）。そのうち開始時刻が今より後で、変更によって新しく営業時間の外・定休日・休業日にかかる予約（変更の前からかかっていたものは除く）を数え、1 件以上なら確認を出します（要件 53）。これらの読み込みに失敗したときは、保存しません。予約は自動ではキャンセルも変更もしません（要件 52）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `customerUid` | string | 予約したお客さんのアカウントの ID |
| `customerName` | string | 予約した時点のお客さんのお名前（プロフィールの姓と名を全角スペースでつないだもの。技術的な決定 49、#134 要件 4）。プロフィールでお名前を直しても、すでに入っている予約のお名前は変えない |
| `staffMemberId` | string | 担当者の ID |
| `menuId` | string | メニューの ID |
| `menuName` | string | 予約した時点のメニューの名前 |
| `durationMinutes` | number | 所要時間（分） |
| `priceYen` | number | 予約した時点の料金（円、税込） |
| `startAt` | timestamp | 開始時刻 |
| `endAt` | timestamp | 終了時刻（`startAt` に所要時間を足した値） |
| `status` | string | `booked`（予約済み）か `cancelled`（キャンセル済み） |
| `createdAt` | timestamp | 予約した日時（サーバーの時刻） |
| `cancelledAt` | timestamp | キャンセルした日時（サーバーの時刻）。キャンセル済みの予約だけが持つ |
| `cancelledBy` | string | 誰がキャンセルしたか。`customer` か `staff`。キャンセル済みの予約だけが持つ |

| 誰が読める | 誰が書ける |
| --- | --- |
| お客さん（自分の予約だけ）<br>その店舗のスタッフ（すべての予約） | 作成: お客さん（スタッフのアカウントではない）が自分の予約だけ。`status` が `booked`、`menuName`・`durationMinutes`・`priceYen` がメニューと同じでメニューが公開中、担当者が存在して `isActive` が true、`endAt` が `startAt` に所要時間を足した値、所要時間ぶんの占有の記録が同じ書き込みの中で作られてこの予約を指す（技術的な決定 50）。項目は上の表の `cancelledAt`・`cancelledBy` を除くものだけ<br>キャンセル（変更）: `status` を `booked` から `cancelled` にし、`cancelledAt`（サーバーの時刻）と `cancelledBy` を書くことだけ（ほかの項目は変えられない）。お客さんは自分の予約をキャンセル受付期限（予約日の前日の `customerCancelDeadlineHour` 時、日本時間。設定がなければ予約日の 0:00）より前まで `cancelledBy: customer` で、その店舗のスタッフは開始時刻より前まで `cancelledBy: staff` で（技術的な決定 51）<br>削除: できない |

## 4. シーケンス図

### 予約の確定と二重予約の防止

この図で分かること: A さんと B さんがほぼ同時に同じ時間を確定しても、予約が入るのは先に書き込めた A さんだけで、B さんは「枠の競合」のダイアログを閉じると日時選択に戻ること。場面は、仕様の説明資料（`docs/client/reservation-overview.html`。手元のブラウザで開く）の「同時に同じ時間が予約されたら」と同じです。

```mermaid
sequenceDiagram
    autonumber
    participant A as A さんのアプリ
    participant B as B さんのアプリ
    participant FS as Firestore（トランザクション）
    participant R as セキュリティルール

    Note over A,B: 2 人とも 11/13 14:00 を選び、「予約を確定する」を押す
    A->>A: 予約 ID を先に決める
    B->>B: 予約 ID を先に決める
    Note over A,B: それぞれ、メニュー・これからの予約・担当者と一緒に予約の決まりの設定を読み、予約できる期間（予約を受け付ける期間・当日予約の締切）の中かを確かめる。<br/>外なら何も書かず、「選んだ日時は予約できなくなりました。…」で日時選択に戻る。読めなければ「保存できませんでした。…」
    A->>FS: トランザクションを始め、14:00 からの占有の記録を読む
    FS-->>A: 占有の記録はない
    B->>FS: トランザクションを始め、14:00 からの占有の記録を読む
    FS-->>B: 占有の記録はない
    A->>FS: 予約本体と、所要時間ぶんの占有の記録を 1 回で書く
    FS->>R: 書き込んでよいか
    R-->>FS: よい（自分の予約で、占有の記録がこの予約を指している）
    FS-->>A: 成功
    Note over A: 「ご予約が確定しました」（完了画面へ）
    B->>FS: 予約本体と、所要時間ぶんの占有の記録を 1 回で書く
    alt 読んだあとに占有の記録が変わったことで拒否される
        FS-->>B: 失敗。何も書かない
        B->>FS: トランザクションをやり直し、占有の記録を読む
        FS-->>B: A さんの予約を指す占有の記録がある
        Note over B: 何も書かずに「枠の競合」で失敗する
    else セキュリティルールで拒否される
        FS->>R: 書き込んでよいか
        R-->>FS: だめ（すでにある占有の記録は書き換えられない）
        FS-->>B: 拒否（permission-denied）。何も書かない
        Note over B: 拒否を「枠の競合」として扱う（やり直しはしない）
    end
    Note over B: 内容の確認の画面に「この時間は先に予約が入りました」のダイアログ（D-05）。<br/>「日時を選び直す」・外・端末の戻るのどれで閉じても、<br/>選んでいたメニューと日付のまま、日時選択に戻る
```

- 予約 ID は、トランザクションの前にアプリが決め、占有の記録の `reservationId` に入れて書きます（技術的な決定 56）。
- B さんの書き込みがどちらの経路で拒否されるか（読んだあとの変化か、セキュリティルールか）は、Firestore のサーバーの中の順番によるので、図には両方を描いています。どちらでも何も書かれず、B さんの画面の結果は同じです。
- 占有の記録は ID が開始時刻なので、同じ担当者の同じ時間に 1 件しか存在できません。予約本体と占有の記録は 1 回のトランザクションで書くので、片方だけが残ることもありません（技術的な決定 3・4）。
- セキュリティルールは、占有の記録を作るのを予約本体と同じ書き込みの中でだけ許し、すでにある占有の記録を書き換えることを許しません（技術的な決定 50・51）。アプリを通さずに書いても二重予約は作れず、ルールに拒否されたとき（`permission-denied`）も、アプリは「枠の競合」として扱います（技術的な決定 52 の表）。
- 15 秒のタイムアウトのあとにもう一度確定するときは、同じ予約 ID で送り直します。前の確定が成立していて、占有の記録がすべてその ID を指していれば、何も書かずに成功とします（予約は 2 件になりません）。送り直しの時点で予約できる期間の外になっていても（当日予約の締切を過ぎたなど）、これからの予約の中に同じ ID の予約がもうあれば、期間の外としては断らず、この送り直しの扱いに任せます（前の確定は成立しているため）。
- 「予約を受け付ける期間・当日予約の締切（予約の決まりの設定）」「同時に 3 件まで」「営業時間内」は、確定の前にアプリが確かめるだけで、セキュリティルールでは保証しません（技術的な決定 7。割り切った点は [tradeoffs.md の「割り切った点」](tradeoffs.md#2-割り切った点)）。
- キャンセルも、状態の変更と占有の記録の削除を 1 回のトランザクションで行います（次の「予約のキャンセル」）。

関係するコード: [reservation_repository.dart](../lib/features/reservation/data/reservation_repository.dart)（トランザクション）・[reservation_service.dart](../lib/features/reservation/application/reservation_service.dart)（確定の前の確かめと書き込み、タイムアウト）・[reservation_confirm_controller.dart](../lib/features/reservation/presentation/reservation_confirm_controller.dart)（二度押しの防止と、送り直す予約 ID の保持）・[reservation_confirm_page.dart](../lib/features/reservation/presentation/reservation_confirm_page.dart)（日時選択に戻す）・[firestore_write.dart](../lib/core/firebase/firestore_write.dart)（失敗の変換）・[firestore.rules](../firestore.rules)（`slots` と `reservations` のルール）

### 予約のキャンセル

この図で分かること: お客さんが予約詳細で「キャンセルする」を押すと、その時点のキャンセル受付期限の設定を読み直して期限を確かめ、予約の状態の変更と占有の記録の削除が 1 回の書き込みで行われ、その時間がすぐに空き枠に戻ること（要件 40、技術的な決定 4、#112 要件 12〜14）。

```mermaid
sequenceDiagram
    autonumber
    actor U as お客さん
    participant App as アプリ（予約詳細）
    participant FS as Firestore（トランザクション）
    participant R as セキュリティルール

    U->>App: キャンセル受付期限の前の予約の「予約をキャンセルする」を押す
    App-->>U: 「この予約をキャンセルしますか？」
    U->>App: 「キャンセルする」を押す
    App->>FS: 予約の決まりの設定（settings/bookingRules）を 1 回読む
    alt 読めない（通信できない・キャッシュにもない）
        FS-->>App: 失敗
        Note over App: 既定の値では動かず、何も書かずに<br/>「保存できませんでした。…」（要件 59、#112 要件 20）
    else 読めた（ドキュメントがなければ前日 24 時）
        FS-->>App: キャンセル受付期限（前日の何時まで）
    end
    Note over App: 端末の時計で、キャンセル受付期限（予約日の前日の設定の時刻、日本時間）より前かを確かめる。<br/>過ぎていたら何も書かず、「キャンセルの期限を過ぎました。お店へお電話ください」に替える
    App->>FS: トランザクションを始め、予約本体を読む
    FS-->>App: 予約済み（担当者・開始時刻・所要時間）
    App->>FS: 所要時間ぶんの占有の記録を読む
    FS-->>App: この予約を指す占有の記録
    App->>FS: 予約を「キャンセル済み」にし（cancelledAt・cancelledBy: customer）、<br/>この予約を指す占有の記録を消す。1 回で書く
    FS->>R: 書き込んでよいか
    Note over R: 予約の決まりの設定を読み、キャンセル受付期限を求める<br/>（ドキュメントがない・値が選択肢の外なら前日 24 時）
    alt キャンセル受付期限より前で、自分の予約
        R-->>FS: よい（変えたのは 3 つの項目だけ。消す記録が、この書き込みでキャンセル済みになる予約を指す）
        FS-->>App: 成功
        Note over App: 元の画面のまま「キャンセルしました」。<br/>予約の印は「キャンセル」になり、マイページでは「予約履歴」に移る
    else キャンセル受付期限を過ぎていた（端末の時計の遅れ、書き込みの間にスタッフが期限を早めたなど）
        R-->>FS: だめ
        FS-->>App: 拒否（permission-denied）。何も書かない
        alt 端末の時計で、期限まで 1 分以内か、もう過ぎている（設定を読み直した期限でも確かめる）
            Note over App: 期限を過ぎたための失敗として、画面を移動せずに<br/>「保存できませんでした。…」（要件 59）
        else 期限まで 1 分より前（端末の時計が大きく遅れているなど）
            Note over App: 認証の失効として「もう一度ログインしてください」のダイアログ（D-11）を出し、<br/>「ログイン画面へ」でログアウトしてログイン画面に移す（技術的な決定 52）
        end
    end
```

- 予約がすでに同じ役割（お客さん）でキャンセル済みなら、何も書かずに成功とします。15 秒のタイムアウトのあとに前のキャンセルが成立していた場合に、もう一度押しても失敗にしないためです。確認の間に別の役割（スタッフ）がキャンセルしていたときは、何も書かずに失敗にし、「保存できませんでした。…」を出します（予約詳細の印は「キャンセル」になります）。
- 消すのは、読んだ占有の記録のうち、この予約を指すものだけです。占有の記録は同時に読みます。
- スタッフのキャンセル（スタッフの予約一覧）も、同じ確認のダイアログと、予約のサービスのキャンセルの手順を `cancelledBy: staff` で使います。アプリとルールの両方で、開始時刻より前（当日も可）かを確かめます。お客さんへの通知は送りません（要件 47）。確認の間にお客さんがキャンセルしていたときは、上と同じく失敗として出します。期限の近くでルールに拒否されたときの扱い（図の最後の分かれ道）も、お客さんと同じで、期限を開始時刻として判定します。
- 失敗・15 秒のタイムアウトでは、画面を移動せずに「保存できませんでした。…」を出します（要件 59）。
- キャンセル受付期限は、予約したときではなく、キャンセルしようとした時点の設定で決めます（#112 要件 14）。予約詳細は設定を購読していて、開いている間にスタッフが変えると、期限の案内とボタンもすぐ替わります。開いたまま期限の時刻になったときも、描き直して「予約をキャンセルする」を消します。設定を読めないときは、予約詳細全体に再試行を出し、既定の値では動きません（#112 要件 20）。
- ルールは、書き込みが届いた時点のサーバーの時刻で期限を確かめるので、端末の時計で期限の前に押しても、届いた時点で過ぎていれば拒否されます（`permission-denied`）。拒否は技術的な決定 52 では認証の失効ですが、端末の時計で期限まで 1 分以内（またはもう過ぎている）のときは、期限を過ぎたための失敗とみなして「保存できませんでした。…」を出します（[cancellation_deadline.dart](../lib/features/reservation/domain/cancellation_deadline.dart) の `isNearCancelDeadline`）。1 分は、15 秒のタイムアウトと端末の時計の少しのずれを見込んだ幅です。「予約をキャンセルする」は、端末の時計で期限を過ぎた時点で消えます。

関係するコード: [reservation_detail_page.dart](../lib/features/reservation/presentation/reservation_detail_page.dart)（確認と結果の表示）・[staff_reservations_page.dart](../lib/features/staff_reservation/presentation/staff_reservations_page.dart)（スタッフの確認と結果の表示）・[reservation_service.dart](../lib/features/reservation/application/reservation_service.dart)（期限の確かめと書き込みと、期限の近くの拒否の扱い。お客さんとスタッフで共通）・[customer_reservation_cancel_controller.dart](../lib/features/reservation/presentation/customer_reservation_cancel_controller.dart)・[staff_reservation_cancel_controller.dart](../lib/features/staff_reservation/presentation/staff_reservation_cancel_controller.dart)（予約詳細とスタッフの予約一覧のキャンセルの状態）・[cancellation_deadline.dart](../lib/features/reservation/domain/cancellation_deadline.dart)（キャンセルの期限）・[reservation_repository.dart](../lib/features/reservation/data/reservation_repository.dart)（トランザクション）・[firestore.rules](../firestore.rules)（`reservations` の `update` と `slots` の `delete`）

### ログインと役割による画面の振り分け

この図で分かること: ログインのあと、アプリがメンバーのドキュメントを読んで役割を決め、お客さんとスタッフを別の最初の画面（お客さんのホームと管理者のホーム）へ振り分けること。お客さんのときは、プロフィールがあるかをサーバーで確かめ、なければ会員番号を付けて作ってから進むこと（#134 要件 27〜30）。役割とプロフィールが分かるまでは行き先を決めないこと（技術的な決定 28）。ログインしていない人の最初の画面はようこそ（`/welcome`）で、ログイン画面はようこその「ログイン」から開くこと（#87 要件 15）。

```mermaid
sequenceDiagram
    autonumber
    actor U as 使う人
    participant App as アプリ（ルーター）
    participant Auth as Firebase Auth
    participant M as Firestore（メンバー）
    participant P as Firestore（プロフィールと次の会員番号）

    U->>App: アプリを開く
    App-->>U: ようこそ（/welcome）。「ログイン」でログイン画面（/login）を開く
    alt お試しのお客さん（匿名ログイン）
        U->>App: ログイン画面（公開デモではアカウント登録の画面でも）で「お客さんとして試す」を押す
        App->>Auth: 匿名でログインする
        Auth-->>App: ログイン状態（匿名のアカウント）
        Note over App: 役割とプロフィールが分かるまで進行表示を出し、行き先を決めない
        par お名前の保存と役割の読み込みは、互いを待たずに進む
            App->>Auth: 自動で付けたお名前（ゲスト-A1B2）を表示名に保存する
        and
            App->>M: 自分のメンバーのドキュメントを読む
            M-->>App: ドキュメントはない（サーバーで確かめた結果）
        end
        Note over App: お客さん。表示名の保存が終わるのを待ってから、表示名でプロフィールの作り方を決める
        App->>P: トランザクションで、次の会員番号と自分のプロフィールを読む
        P-->>App: プロフィールはない（next は 1。ドキュメントがないときも 1）
        App->>P: 姓「ゲスト」・名「A1B2」・会員番号 1 のプロフィールを作り、next を 2 にする（同じトランザクション）
        App->>Auth: 表示名を「ゲスト A1B2」に書き直す（待たない。失敗しても成功のまま）
        App-->>U: お客さんとして、お客さんのホーム（/home）へ。お名前はプロフィールから出す
    else アカウント登録（エミュレータに接続した開発環境）
        U->>App: アカウント登録の画面で、姓・名・セイ・メイ・電話番号・メールアドレス・パスワード（・生年月日）を入れて「登録する」を押す
        Note over App: 入力の決まりで確かめる（合わなければ、欄の下にエラーの文を出して登録しない）
        App->>Auth: メールアドレスとパスワードでアカウントを作る
        Auth-->>App: ログイン状態（作ったアカウント）
        Note over App: 作ったアカウントの uid と登録の入力を、アプリを閉じるまで覚えておく（登録が失敗したとき・ログアウトしたとき・作り終わったときに捨てる）
        App->>M: 自分のメンバーのドキュメントを読む
        M-->>App: ドキュメントはない
        Note over App: お客さん。登録の入力を渡し終わるのを待ってから、uid が同じ登録の入力で作る
        App->>P: 登録の入力（電話番号は数字だけ）と会員番号のプロフィールを作り、next を 1 つ進める（同じトランザクション）
        App->>Auth: 表示名を「姓 名」に書く（待たない。失敗しても成功のまま）
        App-->>U: お客さんのホーム（/home）へ
    else メールアドレスのお客さん（この Spec より前に作ったアカウントなど）
        U->>App: ログイン画面でメールアドレスとパスワードでログインする
        App->>Auth: ログインする
        Auth-->>App: ログイン状態
        App->>M: 自分のメンバーのドキュメントを読む
        M-->>App: ドキュメントはない
        App->>P: トランザクションで、次の会員番号と自分のプロフィールを読む
        alt プロフィールがある
            P-->>App: プロフィールがある（何も書かない）
        else プロフィールがない
            App->>P: 姓は表示名（20 文字まで）、名は空で作り、next を 1 つ進める
        end
        App-->>U: お客さんのホーム（/home）へ
    else デモ用スタッフ
        U->>App: ログイン画面で「スタッフとして試す」を押す
        App->>Auth: デモ用スタッフアカウントでログインする
        Auth-->>App: ログイン状態（デモ用スタッフのアカウント）
        Note over App: 役割が分かるまで進行表示を出し、行き先を決めない
        App->>M: 自分のメンバーのドキュメントを読む
        M-->>App: role が staff のドキュメントがある
        Note over App: スタッフにはプロフィールを作らない
        App-->>U: スタッフとして、管理者のホーム（/staff/home）へ
    else ログインしていない人が URL を直接開いた
        U->>App: お客さんやスタッフの画面の URL（例: /staff/schedule）を開く
        Note over App: 保存されたログイン状態が分かるまで進行表示を出す
        App->>Auth: 保存されたログイン状態を確かめる
        Auth-->>App: ログインしていない
        App-->>U: ようこそ（/welcome）へ
    end
```

- メンバーのドキュメントは、サーバーから読んだ結果だけで役割を決めます。オフラインのときに端末のキャッシュから流れる「ドキュメントなし」で、スタッフをお客さんと決めてしまわないためです。15 秒で読めなければ読み込みの失敗にします（技術的な決定 10・28・52）。
- プロフィールの確かめと作成は、uid ごとに 1 つだけ走らせます。走っている間にログイン状態が流れ直しても（表示名の変更でも流れる）、新しく始めずに今のものを待ちます。15 秒で終わらないとき、通信できないときは、セッションの失敗の画面（再試行・ログアウト）を出し、再試行でログイン状態・役割と一緒にプロフィールの確かめと作成もやり直します（#134 要件 27〜29、技術的な決定 5・6）。
- 匿名でログインすると、表示名を保存する前にログイン状態が流れます。アカウント登録でも、作ったアカウントの uid と登録の入力を覚える前にログイン状態が流れることがあります。プロフィールは表示名か登録の入力から作るので、アカウントを作っている途中（表示名の保存、または登録の入力を覚えるところが終わるまで）は、作るのを待ちます（[auth_repository.dart](../lib/features/auth/data/auth_repository.dart) の `waitForAccountSetup`）。
- 登録の入力は、ログインしたアカウントの uid が登録で作ったアカウントと同じときだけ使います。登録が失敗したとき・ログアウトしたとき（別のアカウントに切り替わったときも）・プロフィールを作り終わったときに捨て、作れなかったときは残して、セッションの失敗の画面の再試行でも使います（#134 要件 27・29、技術的な決定 6。[signup_profile_input.dart](../lib/features/auth/application/signup_profile_input.dart)）。
- 行き先の振り分けは、ルーターの 1 か所（`redirect`）で行います。お客さんがスタッフの URL を開いたとき、スタッフがお客さんの URL を開いたとき、一覧にない URL を開いたときの移り先は、[docs/prd.md](prd.md) の「ようこそ・ログイン・アカウント登録」と「画面に共通の決まり」、コードの [app_redirect.dart](../lib/core/routing/app_redirect.dart) に従います（お客さんの最初の画面はホーム、スタッフは管理者のホーム、ログインしていない人はようこそ）。
- 古い URL は、役割による振り分けの前に新しい URL に置き換えます。`/staff/settings`・`/staff/settings/hours`・`/staff/settings/closed-days` は `/staff/schedule` に、`/staff/settings/menus` の下は `/staff/menus` の下にします（問い合わせの引数は残す）。置き換えたあとの URL で、上の振り分けを行います（#87 技術的な決定 5、[app_redirect.dart](../lib/core/routing/app_redirect.dart) の `legacyRedirectFor`）。
- ログインしていない人が URL を直接開いたときはようこそに移し（#87 要件 15）、ログインのあとは役割ごとの最初の画面に進みます。開こうとしていた URL には戻しません（要件 68）。ログインしていない人が開けるのは、ようこそ・ログインしていない人のお店（`/welcome/shop`）・ログイン・新規登録だけです。ログアウトしたときと、ログインの状態がなくなったときも、ようこそに戻ります。ただし、書き込みで認証の失効が分かり、D-11 の「ログイン画面へ」でログアウトしたときだけは、ボタンの名前のとおりログイン画面に移します（#87 要件 36。[signed_out_landing.dart](../lib/core/routing/signed_out_landing.dart)）。
- 予約の流れの 2〜4 の画面を URL から直接開いたときは、メニュー選択に戻します（要件 67）。
- 前の URL（`/reservations`）は、役割での振り分けの前に新しい URL（`/mypage`）に置き換えます。ログインしていない人やスタッフが開いたときは、置き換えたあとの URL で、上の振り分けのとおりに移ります（[app_redirect.dart](../lib/core/routing/app_redirect.dart) の `legacyRedirectFor`、技術的な決定 5）。

関係するコード: [login_controller.dart](../lib/features/auth/presentation/login_controller.dart)（お試しのログイン）・[signup_page.dart](../lib/features/auth/presentation/signup_page.dart)・[signup_controller.dart](../lib/features/auth/presentation/signup_controller.dart)（アカウント登録と、公開デモのアカウント登録の画面の「お客さんとして試す」）・[signup_profile_input.dart](../lib/features/auth/application/signup_profile_input.dart)（登録の入力と uid の結び付け）・[auth_repository.dart](../lib/features/auth/data/auth_repository.dart)（ログイン・アカウントの作成とお名前の保存）・[app_session_provider.dart](../lib/features/auth/application/app_session_provider.dart)（ログイン状態と役割、プロフィールの確かめと作成）・[member_repository.dart](../lib/features/auth/data/member_repository.dart)（メンバーの読み込み）・[profile_repository.dart](../lib/features/profile/data/profile_repository.dart)（プロフィールの確かめと作成）・[profile_seed.dart](../lib/features/profile/domain/profile_seed.dart)（お試しのお客さんと入力が手元にないときの作り方）・[app_redirect.dart](../lib/core/routing/app_redirect.dart)・[app_router.dart](../lib/core/routing/app_router.dart)（振り分け）

### 毎日のリセット

この図で分かること: 毎日、夜中から朝のあいだに GitHub Actions が鍵ファイルなしで本番に接続し、デモ用スタッフアカウントを先に作り直してから、ほかのアカウントと店舗のデータを初期状態に戻すこと（要件 70・71、技術的な決定 19・21・22）。

```mermaid
sequenceDiagram
    autonumber
    participant GA as GitHub Actions（定期実行）
    participant GC as Google Cloud（Workload Identity 連携）
    participant S as リセットのスクリプト
    participant Auth as Firebase Auth
    participant FS as Firestore

    Note over GA: 毎日 0:17（日本時間）に起動する。<br/>GitHub の混み具合で、数時間遅れることや、飛ばされることがある
    GA->>GA: 実行するブランチが main で、連携の設定（リポジトリの変数）があるかを確かめる
    GA->>GA: 認証情報の設定ファイルを作る（鍵ではなく、GitHub の ID トークンを替えるための設定）
    GA->>S: 本番を初期状態に戻す（確認の入力を省く）
    S->>S: 認証情報が鍵ファイルでないことを確かめる
    S->>GC: 最初に Firebase を呼ぶときに、GitHub が発行した ID トークンを渡す
    GC-->>S: リセット専用のサービスアカウントの、短時間だけ有効な認証情報
    S->>Auth: デモ用スタッフアカウントを削除する
    S->>Auth: 初期値のメールアドレスを使う別のアカウントがあれば、削除する
    S->>Auth: デモ用スタッフアカウントを、同じ ID・初期値で作り直す
    Note over S,Auth: 作り直しの途中で失敗したら、少し待って削除からやり直す（全部で 3 回まで）
    S->>Auth: アカウントの一覧を読み、デモ用スタッフ以外をすべて削除する（匿名を含む）
    loop 消すものが残った、またはサンプル予約が訪問者の予約とぶつかったら、少し待ってやり直す（全部で 3 回まで）
        loop 消すものが残っていないことを確かめられるまで（全部で 5 回まで）
            S->>FS: 店舗のデータのうち、初期データにないものを消す<br/>（予約・占有の記録・休業日・追加されたメニューや担当者・ほかのメンバー・<br/>お客さんのプロフィールと次の会員番号）
        end
        S->>FS: 初期データ（店舗・スタッフの役割・営業時間・予約の決まりの設定（当日予約の締切は開始 2 時間前まで、ほかは既定の値）・初期のメニューと担当者）を、1 回の書き込みで上書きする
        opt 消すものが残っていないことを確かめられたとき
            S->>FS: サンプル予約 4 件と占有の記録を、まだないことを条件に 1 回で書く
            FS-->>S: 成功（同じ時間に訪問者の予約があれば、全体が失敗する）
        end
    end
    S-->>GA: 削除したアカウントの数と、サンプル予約の数
```

- デモ用スタッフアカウントの作り直しを、ほかのアカウントの削除と店舗のデータより先に行うので、そのあとの処理が途中で失敗しても、スタッフはログインできます。作り直しそのものが 3 回続けて失敗したときだけは、デモ用スタッフアカウントがない状態でエラーで終わります。初期データにあるドキュメントは消さずに上書きするので、リセットの間も、スタッフの役割と設定がなくなる時間はありません。
- リセットの間も、訪問者の書き込みは止めていません。削除を繰り返すのと、サンプル予約を「まだないこと」を条件に書くのは、予約と占有の記録の片方だけが残らないようにするためです。店舗のデータの入れ直しが 3 回とも駄目だったときは、サンプル予約を入れずにエラーで終わります。そのときも、店舗の設定とスタッフの役割は初期値に戻っています。
- リセットの時点でログイン中だった人は、アプリの次回起動時か、ログインのトークンの更新（最大 1 時間以内）でようこそに戻ります（要件 72。[tradeoffs.md の「割り切った点」](tradeoffs.md#2-割り切った点)）。設定と再開の手順は [operations.md の「毎日のリセット」](operations.md#5-毎日のリセット) に、リセットの中身の説明は [development.md の「初期データの投入・リセット」](development.md#初期データの投入リセット) にあります。

関係するコード: [reset-demo.yml](../.github/workflows/reset-demo.yml)（定期実行と Workload Identity 連携）・[seed.ts](../tool/firebase/src/seed.ts)（スクリプトの入口）・[connection.ts](../tool/firebase/src/connection.ts)（本番への接続と、鍵ファイルの確かめ）・[reset_demo_data.ts](../tool/firebase/src/reset_demo_data.ts)（リセットの順番）・[seed_data.ts](../tool/firebase/src/seed_data.ts)（初期データとサンプル予約）

## 5. 図を直すルール

次のどれかを変える PR では、同じ PR で該当する図も直します。

| 変えるもの | 直す図 |
| --- | --- |
| Firestore のコレクション・項目・型、`firestore.rules` の読み書きの条件 | データモデル |
| 予約の確定・キャンセルの書き込みの順番、ログインと振り分けの流れ、リセットのスクリプトや定期実行 | 該当するシーケンス図 |
| 層の分け方（画面・状態管理・サービス・リポジトリ、フォルダの層の `presentation`・`application`・`data`・`domain`）、`application` のサービスと組み合わせて読むプロバイダーの追加・削除、機能のフォルダ（`lib/features/` の下）とその画面、CI のジョブ、公開の手順、開発者用スクリプトの種類 | 全体の構成（図の下の機能の表を含む） |
| デザイン案の画面の追加・削除・名前の変更、画面のつながり | 画面遷移図（`build.mjs` で生成し直し、`capture.mjs` で docs/screen-flow/ の画像も撮り直す） |

- レビュー（`/code-review`）のときに、この表に当たる変更があれば、図の中身がコードと合っているかも見ます。
- 図と説明には、「未実装」「未定」「予定」「（#N で実装）」のような、まだできていないことを示す印を残しません。できていない機能は図に描かず、作る作業項目の PR で書き足します。
