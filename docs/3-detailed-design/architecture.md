# 詳細設計書: 全体の構成

この文書で分かること: アプリの層と依存の決まり（クリーンアーキテクチャとの違いを含む）、動いているときと作って届けるまでの構成、図を直すルール。

開発者・PM 向けに、アプリの構成・データ・処理の順番を、図と短い説明でまとめた資料です。細部は、リンク先のコードと [firestore.rules](../../firestore.rules) を正とします。

データモデルは [data-model.md](data-model.md)、シーケンス図は [sequences.md](sequences.md) にあります。どの文書を読めばよいかは [docs/README.md](../README.md) にあります。

- 理由は書き写さず、番号で示します（例: 「#134 技術的な決定 5」）。番号だけのもの（例: 「技術的な決定 4」）は #1 の項目です。
- 仕様書とこの資料が食い違ったときは、コードに合っているほうを正とします。

## 1. 全体の構成

### 動いているときの構成

この図で分かること: 操作が画面 → 状態管理 → サービス → リポジトリを通って Firebase に届くこと。書き込みはトランザクションで行い、セキュリティルールが判定すること。

```mermaid
flowchart LR
    subgraph People["使う人"]
        Browser["ブラウザ（Web 版）"]
        Phone["スマホ（iOS・Android）"]
    end

    subgraph App["Flutter アプリ（Web・iOS・Android で同じコード）"]
        UI["画面"]
        State["状態管理"]
        Service["サービス<br/>複数のリポジトリを組み合わせる"]
        Repo["リポジトリ"]
    end

    subgraph Firebase["Firebase（無料プラン）"]
        Hosting["Hosting<br/>Web 版を配信する"]
        Auth["Auth<br/>メールアドレスとパスワード・匿名"]
        subgraph Firestore["Firestore"]
            Rules["セキュリティルール"]
            Data["データ<br/>stores/demo-store の下"]
        end
    end

    Browser -- "Web 版を読み込む" --> Hosting
    Browser --> UI
    Phone --> UI

    UI -- "操作" --> State
    State -- "1 回書くだけの処理" --> Repo
    State -- "予約の確定・キャンセルなど" --> Service
    Service --> Repo
    Repo -- "トランザクションで書く" --> Rules
    Rules -- "許したときだけ書く" --> Data

    Data -. "リアルタイムの更新" .-> Repo
    Repo -. "読む" .-> State
    Repo -. "読む" .-> Service
    Service -. "組み合わせた結果" .-> State
    State -. "表示する値" .-> UI

    Repo -- "ログイン・ログアウト" --> Auth
```

- 実線は書くとき、点線は読むときの流れです。読める範囲もセキュリティルールが判定します。
- Cloud Functions は使いません。二重予約などの正しさは、トランザクションとセキュリティルールで守ります（技術的な決定 2・6）。
- 書き込みはすべてトランザクションで行います。オフラインのときに保留されて、あとから送られないようにするためです（技術的な決定 9）。
- 画面・状態管理・サービスは Firebase を直接呼ばず、リポジトリ越しに使います。テストでは、リポジトリを偽物に差し替えます（テスト方針 1）。
- スマホ版はストアに出さず、開発者がシミュレータで動かして確かめるだけです（技術的な決定 35）。

### フォルダの層

`lib/features/` の下を機能ごとに分け、その中を 4 つの層に分けます（技術的な決定 25）。使わない層のフォルダは作りません。

| 層 | 置くもの | 図の役割 |
| --- | --- | --- |
| `presentation` | 画面と、画面の状態を持つコントローラー | 画面・状態管理 |
| `application` | 複数のリポジトリを組み合わせるサービスとプロバイダー | サービス |
| `data` | リポジトリ（Firestore・Auth を読み書きするクラス）と、そのプロバイダー | リポジトリ |
| `domain` | データの型と、純粋なロジック | － |

- 参照は `presentation` → `application` → `data` → `domain` の向きだけです。層を飛ばしてもよく、この向きならほかの機能のものも使えます。
- ほかの機能の `presentation` から使うのは、画面の部品（widget）だけです。
- `domain` は Flutter・Firebase・Riverpod を参照しません。Firestore との変換（`Timestamp` など）は `data` に置きます。
- リポジトリのインターフェースは作らず、テストの偽物はクラスを `implements` します。
- 参照の向きと、下の `lib/core/` の決まりは、import を読むテスト（[test/architecture/](../../test/architecture/)）で確かめています。ほかの機能の `presentation` から画面の部品以外を使っていないかは、ファイルからは見分けにくいので、レビューで見ます（テスト方針 12）。

| 機能 | 画面 |
| --- | --- |
| [auth](../../lib/features/auth/) | ようこそ・ログイン・新規登録。ログイン状態と役割を決める |
| [home](../../lib/features/home/) | お客さんのホーム・お店（ログインしていない人のお店も） |
| [reservation](../../lib/features/reservation/) | 予約の流れ（メニュー・日時・確認・完了）・マイページ・予約詳細 |
| [profile](../../lib/features/profile/) | プロフィール編集。お客さんのプロフィールと会員番号 |
| [staff_home](../../lib/features/staff_home/) | 管理者のホーム |
| [staff_reservation](../../lib/features/staff_reservation/) | スタッフの予約一覧 |
| [store_settings](../../lib/features/store_settings/) | 営業時間・予約枠（営業時間・休業日・予約の決まり） |
| [menu](../../lib/features/menu/) | メニュー管理・メニュー登録 |

- 機能をまたぐもの（ルーター・時計・共通の部品・テーマなど）は [lib/core/](../../lib/core/) に置きます（技術的な決定 24）。`lib/core/` は機能を参照しません。ルーティング（`lib/core/routing/`）だけは例外で、画面と、振り分けに要る状態を参照します。
- 主なパッケージ: Riverpod（コード生成。技術的な決定 26）・go_router（技術的な決定 28）・freezed（技術的な決定 27）。

### 作って届けるまでの構成

この図で分かること: コードは PR と CI を通って `main` に入ること。本番への反映は開発者が手元から手動で行い、毎日のリセットだけは GitHub Actions が鍵ファイルなしで行うこと。

```mermaid
flowchart LR
    subgraph Local["開発者の手元"]
        Code["コード"]
        Emulator["エミュレータ<br/>Auth・Firestore"]
        DevScripts["開発者用スクリプト<br/>初期データ・スタッフの役割"]
        AssetScripts["生成のスクリプト<br/>フォント・アイコン・<br/>デザイン案・スクリーンショット"]
        Deploy["手動の firebase deploy"]
    end

    subgraph GitHub["GitHub"]
        PR["プルリクエスト"]
        CI["CI<br/>check・firebase・integration"]
        Main["main"]
        Badge["カバー率のバッジ"]
        Reset["定期実行<br/>毎日のリセット"]
    end

    GoogleCloud["Google Cloud<br/>Workload Identity 連携"]

    subgraph Production["Firebase（本番）"]
        Hosting["Hosting"]
        Rules["ルール・インデックス"]
        Auth["Auth"]
        Firestore["Firestore"]
    end

    Code -- "動かして確かめる" --> Emulator
    DevScripts -- "ふだん" --> Emulator
    AssetScripts -- "できたファイルをコミット" --> Code
    Code --> PR --> CI
    CI -- "スカッシュマージ" --> Main
    Main --> Badge
    Main -- "マージのあと手元で" --> Deploy
    Deploy --> Hosting
    Deploy --> Rules

    Reset -- "鍵ファイルなしで認証" --> GoogleCloud
    Reset --> Auth
    Reset --> Firestore
    DevScripts -. "本番を指定したときだけ" .-> Auth
    DevScripts -. "本番を指定したときだけ" .-> Firestore
```

- CI から自動ではデプロイしません（技術的な決定 36）。手順は [operations.md](../development/operations.md) にあります。
- CI の `firebase`・`integration` は、ジョブの中のエミュレータで確かめ、本番には接続しません。
- 開発者用スクリプトが本番に接続するときは、鍵ファイルではなく開発者の Google アカウントで認証します（技術的な決定 14・20）。毎日のリセットは、GitHub の ID トークンを短時間の認証情報に替えます（技術的な決定 22）。
- 生成のスクリプトは、元を変えたときだけ手元で実行し、できたファイルをコミットします。

| スクリプト | 作るもの | 実行するとき |
| --- | --- | --- |
| [tool/fonts/](../../tool/fonts/) | 使う文字だけに絞った同梱のフォント（#87 技術的な決定 2） | フォントや文言の文字を変えたとき |
| [tool/app_icon/](../../tool/app_icon/) | アプリのアイコンと起動画面（#91） | デザイン案のアイコン・スプラッシュを変えたとき |
| [tool/design_preview/](../../tool/design_preview/) | デザイン案の HTML・画面遷移図とその画像 | デザイン案か画面のつながりを変えたとき |
| [tool/screenshots/](../../tool/screenshots/) | README のスクリーンショット | アプリの見た目を変えたとき |

## 2. クリーンアーキテクチャとの違い

層の分け方と依存の向きは、flutter-firebase-masterclass の controller-service-repository の形に合わせています（技術的な決定 25、#1 L26）。その結果、クリーンアーキテクチャのうち、依存の向きの決まりは取り入れ、クラスの分け方は取り入れていません。

取り入れた点: [フォルダの層](#フォルダの層)の決まりのうち、依存の向きを一方向にすること、`domain` が Flutter・Firebase・Riverpod に依存しないこと、それを import を読むテストで守ること（テスト方針 12）。

取り入れない点と理由:

- リポジトリの抽象（インターフェース）を `domain` に置きません。Dart は具体的なクラスも `implements` で偽物にできるので、抽象を置いてもテストのしやすさが変わらないためです（技術的な決定 25。[フォルダの層](#フォルダの層)）。
- ユースケースのクラスを操作ごとに作りません。手順がある所（予約の確定・キャンセルなど）は `application` 層のサービスがその役割をしており、ほかの操作はリポジトリを呼ぶだけになるためです。公式のガイドも、use-case は要るときだけ足し、view model がリポジトリを直接使う形も認めています。

[Flutter の公式の構成](https://docs.flutter.dev/app-architecture/guide)（UI 層・Data 層・任意の domain 層）との対応は、次のとおりです。

| 公式の構成 | このプロジェクト |
| --- | --- |
| UI 層（view・view model） | `presentation`（画面・コントローラー） |
| Data 層の repository | `data` のリポジトリ |
| Data 層の service（外部の API を包む） | 置きません。リポジトリが Firestore・Auth を直接読み書きします |
| 任意の domain 層（use-case。複数のリポジトリを組み合わせる） | `application` のサービスとプロバイダー |
| domain model（リポジトリが返すデータの型。公式の例では `lib/domain/models/`） | `domain`（データの型と、純粋なロジック） |

- 公式の「service」は Data 層の一番下の部品で、このプロジェクトの `application` のサービスとは別のものです。
- 公式の「domain 層」（use-case）と「domain model」（型）は別のもので、このプロジェクトの `domain` は後者に当たります。

## 3. 図を直すルール

次のものを変える PR では、同じ PR で該当する図と表も直します。

| 変えるもの | 直す所 |
| --- | --- |
| Firestore のコレクション、読み書きの条件 | `data-model.md`（図と表）。お客様に見えるデータの項目が変わるときは `system-overview.md` の扱うデータの項目も |
| 確定・キャンセルの書き込みの順番、ログインと振り分けの流れ、リセット | `sequences.md` の該当するシーケンス図 |
| 層の分け方、機能のフォルダ、CI のジョブ、公開の手順、開発者用スクリプト・生成のスクリプトの種類、使う外部サービス | `architecture.md` の全体の構成（図と表）。基本設計書の構成図と使う外部サービスにかかわるときは `system-overview.md` も |
| デザイン案の画面、画面のつながり | `screen-flow.md` の画面遷移図（`build.mjs` で生成し直し、`capture.mjs` で画像を撮り直す） |

- 図と説明には、「未実装」「予定」のような、まだできていないことの印を残しません。
