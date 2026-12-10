# 詳細設計書: 全体の構成

この文書で分かること: アプリの層と依存の決まり（クリーンアーキテクチャとの違いを含む）、画面と ViewModel の役割の分け方、動いているときと作って届けるまでの構成、図を直すルール。

開発者・PM 向けに、アプリの構成・データ・処理の順番を、図と短い説明でまとめた資料です。細部は、リンク先のコードと [firestore.rules](../../firestore.rules) を正とします。

データモデルは [data-model.md](data-model.md)、シーケンス図は [sequences.md](sequences.md) にあります。どの文書を読めばよいかは [docs/README.md](../README.md) にあります。

- 理由は書き写さず、番号で示します（例: 「#134 技術的な決定 5」）。番号だけのもの（例: 「技術的な決定 4」）は #1 の項目です。
- 仕様書とこの資料が食い違ったときは、コードに合っているほうを正とします。

## 1. 全体の構成

### 動いているときの構成

この図で分かること: 操作が画面 → ViewModel → サービス → リポジトリを通って Firebase に届くこと。書き込みはトランザクションで行い、セキュリティルールが判定すること。

```mermaid
flowchart LR
    subgraph People["使う人"]
        Browser["ブラウザ（Web 版）"]
        Phone["スマホ（iOS・Android）"]
    end

    subgraph App["Flutter アプリ（Web・iOS・Android で同じコード）"]
        UI["画面"]
        State["ViewModel<br/>画面ごとの表示する値と操作"]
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
- 画面・ViewModel・サービスは Firebase を直接呼ばず、リポジトリ越しに使います。テストでは、リポジトリを偽物に差し替えます（テスト方針 1）。
- スマホ版はストアに出さず、開発者がシミュレータで動かして確かめるだけです（技術的な決定 35）。

### フォルダの層

`lib/features/` の下を機能ごとに分け、その中を 4 つの層に分けます（技術的な決定 25）。使わない層のフォルダは作りません。

| 層 | 置くもの | 図の役割 |
| --- | --- | --- |
| `presentation` | 画面と、画面ごとの ViewModel（[画面と ViewModel](#画面と-viewmodelmvvm)） | 画面・ViewModel |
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

### 画面と ViewModel（MVVM）

`presentation` は、画面 1 枚につき 1 つの ViewModel を置きます（#202）。画面が読むのは、自分の ViewModel だけです。表示する値と操作の置き場所を 1 つにして、表示の決まり（期限・今日・読み込み中など）を、画面を作らずに単体テストで確かめられるようにするためです。

```mermaid
flowchart LR
    Page["画面<br/>XxxPage"] -- "操作を呼ぶ" --> VM["ViewModel<br/>XxxViewModel"]
    VM -. "表示する値<br/>XxxUiState" .-> Page
    Page -- "値とコールバック" --> Part["部品・ダイアログ"]
    VM --> App["application・data<br/>のプロバイダー"]
    VM --> Core["lib/core/<br/>時計・環境の設定など"]
    VM --> Cross["画面をまたぐ状態"]
```

ViewModel の形:

- Riverpod の Notifier で、名前は画面に合わせて `XxxViewModel` にします。ファイルは `xxx_page.dart` の隣の `xxx_view_model.dart` で、表示する値の型 `XxxUiState`（freezed）も同じファイルに書きます。ルートの引数で中身が決まる画面は、引数を取る family にしてよいです。
- 表示する値は、画面がそのまま出せる形にまとめます。読み込み中・失敗は `AsyncValue` で表し、画面全体で 1 つなら `AsyncValue<XxxUiState>`、部分ごとに出す画面は `XxxUiState` の項目ごとに持ちます。手本のプロフィール編集は後者で、最初に届くまでは画面全体で読み込み中を出しますが、そのあとは読み直しに失敗しても入力欄を出したままエラーを上に出すため、`profile` の項目に `AsyncValue` を持たせています。
- 操作は、画面のボタンなどから呼ぶメソッドです。「再試行」の読み直しも操作にします（画面は `ref.invalidate` を呼びません）。
- 自動で破棄されるものにします。画面を閉じたあとに購読を残さないためです。書き込みの間に画面を閉じても結果を知らせられるよう、書き込みの操作と、そのあとに呼ばれる操作（認証の失効のあとのログアウト）は、待つ前に要るものを読んでおき、待ったあとは `ref.mounted` を確かめるほかは `ref` を使いません。
- 入力や選んだ値を持つ画面（プロフィール編集・メニュー登録・アカウント登録・営業時間・予約枠・スタッフの予約一覧）の ViewModel は、画面の `State` が作る値（`Object()`）も引数に取り、開いた画面ごとに分けます。閉じるアニメーションの間に同じルートを開き直すと、引数が同じなら前の画面の ViewModel と入力を引き継ぎ、画面に出ていない入力を保存・登録してしまうことや、前の画面で選んだ日付・絞り込みが残ることがあるためです（#221・#271・#278）。
- 手本は、プロフィール編集の [profile_edit_view_model.dart](../../lib/features/profile/presentation/profile_edit_view_model.dart) と、その単体テストです。

画面と ViewModel の役割の分け方:

| 画面（`XxxPage`） | ViewModel |
| --- | --- |
| 入力欄の文字・フォーカス・スクロールの位置（`TextEditingController` など） | 入力チェックの結果と、保存できるかどうか |
| 画面の移動・ダイアログ・画面下部の通知。操作の結果を見て決める | 書き込みの操作。結果を型で返す（何もしなかったときは `null`） |
| 文言（l10n）と、日付・料金の書式 | 「どの状態か」を値や列挙で持つ |
| アプリが前面に戻ったことを受けて、ViewModel の操作を呼ぶ | 時刻で変わる表示（時計を読む）と、表示を求め直すタイマー |
| データが外から変わったときに入力欄へ写す（自分の ViewModel を listen する） | 処理中かどうか。二度押しは ViewModel の中で止める |

- ViewModel は `BuildContext`・go_router・文言を持ちません。`ProviderContainer` だけで単体テストができるようにするためです。画面の移動を ViewModel に入れると、今の移動の動きを作り直すことになり、動きが変わる危険も増えます。
- 操作の途中の確認（予約への影響の確認など）は、画面が操作にコールバックで渡します。認証の失効のあとのログアウトは ViewModel の操作にし、画面が `WriteFailureHandler` に渡します。
- 操作の結果を表示する値にも持つのは、内容の確認だけです。確定の結果を表示する値に入れ、画面が「処理中 → 処理中でない」の変わり目を listen して、移動・ダイアログ・通知を出します。画面を離れても確定を続けるため、結果は操作の戻り値ではなく「画面をまたぐ状態」から届くからです（#202 要件 16。要件 14 の例外）。
- 予約の流れの画面（日時選択・内容の確認・完了）の ViewModel は `XxxUiState?` を返し、`null` を「選んだものが足りず、経路の redirect で戻す前」の意味に使います。画面は `null` のとき、中身を出しません。
- 操作で変わる値（処理中・入力チェックの結果など）は、ViewModel のフィールドに持ち、`build` が走り直すたびに表示する値に入れ直します。`build` が watch しているデータが更新されても、処理中の表示と二度押しの止めが消えないようにするためです。
- ログインとアカウント登録の処理中だけは、ViewModel ではなく `auth` の `application` のプロバイダー（`LoginAttempt`・`SignupAttempt`）が持ち、二度押しもそこで止めます。処理中に戻って画面を開き直しても処理中のままにし、前の処理が終わるまで、もう一度押せないようにするためです（#202 要件 21、#223）。ログインは 3 画面で共有し、登録はログインと分けます（登録の処理中に戻っても、ログインのボタンは押せます）。
- 画面の下の部品・ダイアログは、プロバイダーを読まず、作らず、値とコールバックを引数で受け取ります。部品が自分で読めると、ファイルを分けるだけで「画面が読むのは ViewModel だけ」が破れるためです。`presentation` に置けるプロバイダーは、ViewModel と、下の「画面をまたぐ状態」だけです（#215。ほかの名前の Notifier を、部品として通さないため）。

ViewModel が読んでよいもの:

- `application`・`data` のプロバイダー（ログイン状態を含む）、`lib/core/` のもの（時計・環境の設定・店舗の ID・記録など）、下の「画面をまたぐ状態」。
- ほかの ViewModel は読みません。画面を 1 つ直したときに、別の画面が壊れないようにするためです。複数の画面が使うものは、`application` か「画面をまたぐ状態」に置きます。

画面をまたぐ状態は、画面より長く続くもので、次の 2 つだけです。画面は直接読まず、ViewModel が読みます。足すときは、ここに書きます。

| 状態 | 持つもの | 画面をまたぐ理由 |
| --- | --- | --- |
| 予約の流れの下書き（[reservation_flow.dart](../../lib/features/reservation/presentation/reservation_flow.dart)） | 選んだメニューと日時 | メニュー選択から完了まで、4 つの画面で使う |
| 予約の確定の状態（[reservation_confirmation.dart](../../lib/features/reservation/presentation/reservation_confirmation.dart)） | 選んだメニューと日時ごとの、確定の処理中と結果 | 画面を離れても確定を続け、同じ予約の ID で送り直す |

- この決まり（画面・部品・ViewModel のファイルが import してよいもの、画面ごとの ViewModel のファイル）は、import を読むテスト（[test/architecture/](../../test/architecture/)）で確かめています。
- 画面ではない `app.dart`（ルーターとセッションを読む）と、その中で出すデモ用スタッフの注意書き、ルーティングは、この決まりの対象外です。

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
| [tool/fonts/](../../tool/fonts/) | 使う文字だけに絞った同梱のフォント（#87 技術的な決定 2）。ビルドした Web 版のフォントの検査（`make check-web-fonts`、#234）もここにある | フォントや文言の文字を変えたとき |
| [tool/app_icon/](../../tool/app_icon/) | アプリのアイコンと起動画面（#91） | デザイン案のアイコン・スプラッシュを変えたとき |
| [tool/design_preview/](../../tool/design_preview/) | デザイン案の HTML・画面遷移図とその画像 | デザイン案か画面のつながりを変えたとき |
| [tool/screenshots/](../../tool/screenshots/) | README のスクリーンショット | アプリの見た目を変えたとき |

## 2. クリーンアーキテクチャとの違い

層の分け方と依存の向きは、flutter-firebase-masterclass の controller-service-repository の形に合わせています（技術的な決定 25、#1 L26）。ただし `presentation` は、そこから離れ、画面ごとに ViewModel を置く形にしています（#202 要件 6。[画面と ViewModel](#画面と-viewmodelmvvm)）。`application`・`data`・`domain` の形と依存の向きは、masterclass のままです。

その結果、クリーンアーキテクチャのうち、依存の向きの決まりは取り入れ、クラスの分け方は取り入れていません。

取り入れた点: [フォルダの層](#フォルダの層)の決まりのうち、依存の向きを一方向にすること、`domain` が Flutter・Firebase・Riverpod に依存しないこと、それを import を読むテストで守ること（テスト方針 12）。

取り入れない点と理由:

- リポジトリの抽象（インターフェース）を `domain` に置きません。Dart は具体的なクラスも `implements` で偽物にできるので、抽象を置いてもテストのしやすさが変わらないためです（技術的な決定 25。[フォルダの層](#フォルダの層)）。
- ユースケースのクラスを操作ごとに作りません。手順がある所（予約の確定・キャンセルなど）は `application` 層のサービスがその役割をしており、ほかの操作はリポジトリを呼ぶだけになるためです。公式のガイドも、use-case は要るときだけ足し、view model がリポジトリを直接使う形も認めています。

[Flutter の公式の構成](https://docs.flutter.dev/app-architecture/guide)（UI 層・Data 層・任意の domain 層）との対応は、次のとおりです。

| 公式の構成 | このプロジェクト |
| --- | --- |
| UI 層（view・view model） | `presentation`（画面・ViewModel） |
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
| Firestore のコレクションと保存する項目、読み書きの条件、アカウントに持つ項目 | `data-model.md`（図と表）と、`system-overview.md` の扱うデータの項目 |
| 確定・キャンセルの書き込みの順番、ログインと振り分けの流れ、リセット | `sequences.md` の該当するシーケンス図 |
| 層の分け方、機能のフォルダ、CI のジョブ、公開の手順、開発者用スクリプト・生成のスクリプトの種類、使う外部サービス | `architecture.md` の全体の構成（図と表）。基本設計書の構成図と使う外部サービスにかかわるときは `system-overview.md` も |
| 画面と ViewModel の決まり、画面をまたぐ状態 | `architecture.md` の[画面と ViewModel](#画面と-viewmodelmvvm)（図と表） |
| デザイン案の画面、画面のつながり | `screen-flow.md` の画面遷移図（`build.mjs` で生成し直し、`capture.mjs` で画像を撮り直す） |

- 図と説明には、「未実装」「予定」のような、まだできていないことの印を残しません。
