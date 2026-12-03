# 詳細設計書

開発者・PM 向けに、アプリの構成・データ・処理の順番を、図と短い説明でまとめた資料です。細部は、リンク先のコードと [firestore.rules](../../firestore.rules) を正とします。

## 1. 読む人ごとの案内

| 知りたいこと | 読む資料 |
| --- | --- |
| 画面と使い方 | [screen-flow.md](../2-basic-design/screen-flow.md)（画面遷移図） |
| 今の要件 | [requirements.md](../1-requirements/requirements.md) |
| 決めた理由 | 仕様書の Issue（`spec` のラベル。最初は [#1](https://github.com/appforet/flutter-reservation-app/issues/1)） |
| 手元での開発・テスト | [development.md](../development/development.md) |
| 公開とリセットの運用 | [operations.md](../development/operations.md)・[tradeoffs.md](../development/tradeoffs.md) |

- 理由は書き写さず、番号で示します（例: 「#134 技術的な決定 5」）。番号だけのもの（例: 「技術的な決定 4」）は #1 の項目です。
- 仕様書とこの資料が食い違ったときは、コードに合っているほうを正とします。

## 2. 全体の構成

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

## 3. データモデル

データはすべて `stores/{storeId}` の下に置きます。MVP では店舗は 1 件（`demo-store`）です（技術的な決定 1・47〜49）。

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
    settings["設定"] {
        string id PK "businessHours・bookingRules"
    }
    dateOverride["休業日"] {
        string date PK "yyyy-MM-dd"
    }
    customer["お客さんのプロフィール"] {
        string uid PK "アカウントの ID"
        number memberNumber "会員番号"
    }
    counter["次の会員番号"] {
        number next
    }
    reservation["予約"] {
        string reservationId PK
        string staffMemberId FK "担当者"
        string menuId FK "メニュー"
        string customerUid "お客さん"
    }

    store ||--o{ member : "スタッフの役割"
    store ||--o{ staffMember : "持つ"
    store ||--o{ menu : "持つ"
    store ||--o{ settings : "持つ"
    store ||--o{ dateOverride : "持つ"
    store ||--o{ reservation : "持つ"
    store ||--o{ customer : "お客さんごとに 1 件"
    store ||--o| counter : "持つ"
    staffMember ||--o{ slot : "30 分ごとに持つ"
    staffMember ||--o{ reservation : "担当する"
    menu ||--o{ reservation : "予約される"
    reservation ||--o{ slot : "時間を占有する"
```

| コレクション（`stores/{storeId}/` の下） | 中身 | 読める人 | 書ける人 |
| --- | --- | --- | --- |
| （店舗そのもの） | 店舗名 | ログイン済みの人（1 件ずつ） | スクリプトだけ |
| `members/{uid}` | `role: staff` ならスタッフ | 本人 | スクリプトだけ |
| `customers/{uid}` | お客さんのプロフィールと会員番号 | 本人・スタッフ | 本人 |
| `counters/memberNumber` | 次の会員番号 | ログイン済みの人 | プロフィールの作成と一緒にだけ |
| `staffMembers/{id}` | 担当者（MVP では 1 人） | ログイン済みの人 | スタッフ |
| `staffMembers/{id}/slots/{slotId}` | 予約が占める 30 分 | ログイン済みの人 | 予約の作成・キャンセルと一緒にだけ |
| `menus/{menuId}` | メニュー（名前・所要時間・料金・公開中か） | ログイン済みの人 | スタッフ |
| `settings/businessHours` | 曜日ごとの営業時間 | 誰でも | スタッフ |
| `settings/bookingRules` | 予約の決まり（予約枠の間隔・受け付ける期間・当日予約の締切・キャンセル受付期限） | ログイン済みの人 | スタッフ |
| `dateOverrides/{yyyy-MM-dd}` | 休業日 | 誰でも | スタッフ |
| `reservations/{id}` | 予約 | 本人・スタッフ | 作成: お客さん。キャンセル: 本人（期限まで）・スタッフ（開始まで） |

- 項目・型・入力の制限は、[firestore.rules](../../firestore.rules) と各リポジトリ（`lib/features/*/data/`）を見てください。開発者用スクリプト（Admin SDK）はルールに関係なく読み書きします（技術的な決定 19）。
- 予約は担当者の下ではなく、店舗の下に置きます（技術的な決定 47）。
- 占有の記録は ID が開始時刻なので、同じ担当者の同じ時間に 1 件しか存在できません。キャンセルした予約の記録は消します（技術的な決定 3・4・48）。お客さんの名前は入れません（技術的な決定 5）。
- 予約は、その時点のお客さんのお名前と、メニューの名前・所要時間・料金を写して持ちます。プロフィールやメニューをあとで変えても、予約の表示は変わりません（技術的な決定 49）。
- 役割・プロフィールの有無・設定は、サーバーから読んだ結果だけで決めます。オフラインのときにキャッシュから流れる「ドキュメントなし」で、スタッフをお客さんにしたり、プロフィールを作り直したり、設定を既定の値にしたりしないためです（キャッシュにもないときは、読めなかったことにします。技術的な決定 10、#134 技術的な決定 5、#112 要件 20）。
- サーバーで設定のドキュメントや項目がないときは、営業時間は定休日、予約の決まりは既定の値として扱います（#112 技術的な決定 1）。
- 「予約を受け付ける期間・当日予約の締切」「同時に 3 件まで」「営業時間内」は、アプリだけで確かめ、ルールでは保証しません（技術的な決定 7。[tradeoffs.md](../development/tradeoffs.md#2-割り切った点)）。

## 4. シーケンス図

### 予約の確定と二重予約の防止

この図で分かること: 2 人がほぼ同時に同じ時間を確定しても、予約が入るのは先に書けた 1 人だけで、もう 1 人は日時選択に戻ること。

```mermaid
sequenceDiagram
    autonumber
    participant A as A さんのアプリ
    participant B as B さんのアプリ
    participant FS as Firestore（トランザクション）
    participant R as セキュリティルール

    Note over A,B: 2 人とも同じ時間を選び、「予約を確定する」を押す
    Note over A,B: それぞれ予約 ID を先に決め、メニュー・これからの予約・予約の決まり・担当者・プロフィールを読んで確かめる
    A->>FS: 占有の記録を読む
    FS-->>A: ない
    B->>FS: 占有の記録を読む
    FS-->>B: ない
    A->>FS: 予約と占有の記録を 1 回で書く
    FS->>R: 書いてよいか
    R-->>FS: よい
    FS-->>A: 成功（完了画面へ）
    B->>FS: 予約と占有の記録を 1 回で書く
    alt 読んだあとに記録が変わっていた
        FS-->>B: やり直し → A さんの記録がある → 「枠の競合」
    else ルールが拒否した
        R-->>FS: だめ（すでにある記録は書き換えられない）
        FS-->>B: permission-denied → 「枠の競合」として扱う
    end
    Note over B: 「この時間は先に予約が入りました」→ 同じメニュー・日付のまま日時選択へ
```

- B さんの書き込みがどちらの分かれ道で拒否されるかは、Firestore のサーバーの中の順番によります。どちらでも何も書かれず、B さんから見た結果は同じです。
- 予約と占有の記録は 1 回のトランザクションで書くので、片方だけが残ることはありません（技術的な決定 3・4）。
- ルールは、占有の記録を予約と同じ書き込みの中でだけ作れるようにします。アプリを通さずに書いても、二重予約は作れません（技術的な決定 50〜52）。
- 15 秒のタイムアウトのあとに確定し直すときは、同じ予約 ID で送ります。前の確定が成立していれば、何も書かずに成功とします（技術的な決定 56）。

関係するコード: [reservation_service.dart](../../lib/features/reservation/application/reservation_service.dart)・[reservation_repository.dart](../../lib/features/reservation/data/reservation_repository.dart)・[reservation_confirm_controller.dart](../../lib/features/reservation/presentation/reservation_confirm_controller.dart)・[firestore.rules](../../firestore.rules)

### 予約のキャンセル

この図で分かること: キャンセルは、その時点の期限の設定で確かめ、予約の状態の変更と占有の記録の削除を 1 回で書くこと。空いた時間はすぐに予約できるようになること（要件 40、#112 要件 12〜14）。

```mermaid
sequenceDiagram
    autonumber
    actor U as お客さん
    participant App as アプリ（予約詳細）
    participant FS as Firestore（トランザクション）
    participant R as セキュリティルール

    U->>App: 「予約をキャンセルする」→ 確認で「キャンセルする」
    App->>FS: 予約の決まり（キャンセル受付期限）を読み直す
    Note over App: 読めない・期限を過ぎていたら、何も書かずに知らせる
    App->>FS: 予約と占有の記録を読み、<br/>「キャンセル済み」にして記録を消す（1 回で書く）
    FS->>R: 書いてよいか（期限と持ち主を確かめる）
    alt よい
        FS-->>App: 成功 → 「キャンセルしました」
    else だめ（書き込みが届いたときに期限を過ぎていたなど）
        FS-->>App: permission-denied
        Note over App: 期限まで 1 分以内なら「保存できませんでした」、<br/>そうでなければ認証の失効として扱う（技術的な決定 52）
    end
```

- スタッフのキャンセル（予約一覧）は、設定を読まず、期限は開始時刻です（要件 46）。書き込みとルールの確かめは同じです。
- 期限は、予約したときではなく、キャンセルしようとした時点の設定で決めます（#112 要件 14）。
- 同じ役割（お客さん・スタッフ）ですでにキャンセル済みなら、何も書かずに成功とします（タイムアウトのあとに押し直したとき）。役割が違えば（確認の間にスタッフがキャンセルしていたなど）、何も書かずに失敗にします。

関係するコード: [reservation_service.dart](../../lib/features/reservation/application/reservation_service.dart)・[cancellation_deadline.dart](../../lib/features/reservation/domain/cancellation_deadline.dart)・[reservation_repository.dart](../../lib/features/reservation/data/reservation_repository.dart)・[firestore.rules](../../firestore.rules)

### ログインと役割による画面の振り分け

この図で分かること: ログインのあと、メンバーのドキュメントで役割を決め、お客さんとスタッフを別の最初の画面へ振り分けること。お客さんは、プロフィールがなければ会員番号を付けて作ってから進むこと（#134 要件 27〜30）。

```mermaid
sequenceDiagram
    autonumber
    actor U as 使う人
    participant App as アプリ（ルーター）
    participant Auth as Firebase Auth
    participant M as Firestore（メンバー）
    participant P as Firestore（プロフィール）

    U->>App: アプリを開く
    App-->>U: ようこそ（/welcome）
    U->>App: ログイン（お客さんとして試す・スタッフとして試す・メールアドレス）
    App->>Auth: ログインする
    Auth-->>App: ログイン状態
    Note over App: 役割が分かるまで進行表示を出し、行き先を決めない
    App->>M: 自分のメンバーのドキュメントを読む（サーバーから）
    alt role が staff
        App-->>U: 管理者のホーム（/staff/home）
    else staff でない（ドキュメントがないときも。お客さん）
        App->>P: プロフィールと次の会員番号を読む（トランザクション）
        opt プロフィールがない
            App->>P: 会員番号を付けて作り、次の会員番号を 1 つ進める
        end
        App-->>U: お客さんのホーム（/home）
    end
```

- 振り分けはルーターの 1 か所（[app_redirect.dart](../../lib/core/routing/app_redirect.dart)）で行います。決まりは [requirements.md](../1-requirements/requirements.md) の「ようこそ・ログイン・アカウント登録」と「画面に共通の決まり」にあります。
- ログインしていない人が URL を直接開くと、ようこそに移します。ログインのあとは、開こうとしていた URL には戻しません（要件 68）。
- 15 秒で読めない・通信できないときは、再試行とログアウトの画面を出します（技術的な決定 52、#134 要件 29）。
- プロフィールは、お試しのお客さんは自動のお名前（ゲスト A1B2 など）から、アカウント登録では登録の入力から作ります（#134 技術的な決定 6）。

関係するコード: [app_session_provider.dart](../../lib/features/auth/application/app_session_provider.dart)・[app_redirect.dart](../../lib/core/routing/app_redirect.dart)・[profile_repository.dart](../../lib/features/profile/data/profile_repository.dart)・[member_repository.dart](../../lib/features/auth/data/member_repository.dart)

### 毎日のリセット

この図で分かること: 毎日、GitHub Actions が鍵ファイルなしで本番に接続し、デモ用スタッフアカウントを先に作り直してから、ほかのアカウントと店舗のデータを初期状態に戻すこと（要件 70・71、技術的な決定 19・21・22）。

```mermaid
sequenceDiagram
    autonumber
    participant GA as GitHub Actions（毎日 0:17）
    participant GC as Google Cloud
    participant S as リセットのスクリプト
    participant Auth as Firebase Auth
    participant FS as Firestore

    GA->>S: 本番を初期状態に戻す
    S->>GC: GitHub の ID トークンを渡す
    GC-->>S: 短時間だけ有効な認証情報
    S->>Auth: デモ用スタッフアカウントを作り直す
    S->>Auth: ほかのアカウントをすべて消す
    S->>FS: 初期データにないもの（予約・プロフィールなど）を消す
    S->>FS: 初期データ（店舗・役割・設定・メニュー）を上書きする
    S->>FS: サンプル予約を入れる
```

- スタッフアカウントを先に作り直すので、途中で失敗しても、スタッフはログインできます。初期データは消さずに上書きするので、リセットの間も役割と設定はなくなりません。
- 訪問者の書き込みは止めていないので、失敗したら少し待ってやり直します。中身の詳しい説明は [development.md](../development/development.md#初期データの投入リセット)、設定の手順は [operations.md](../development/operations.md#5-毎日のリセット) にあります。

関係するコード: [reset-demo.yml](../../.github/workflows/reset-demo.yml)・[reset_demo_data.ts](../../tool/firebase/src/reset_demo_data.ts)・[seed_data.ts](../../tool/firebase/src/seed_data.ts)

## 5. 図を直すルール

次のものを変える PR では、同じ PR で該当する図と表も直します。

| 変えるもの | 直す所 |
| --- | --- |
| Firestore のコレクション、読み書きの条件 | データモデル（図と表） |
| 確定・キャンセルの書き込みの順番、ログインと振り分けの流れ、リセット | 該当するシーケンス図 |
| 層の分け方、機能のフォルダ、CI のジョブ、公開の手順、開発者用スクリプト・生成のスクリプトの種類 | 全体の構成（図と表） |
| デザイン案の画面、画面のつながり | 画面遷移図（`build.mjs` で生成し直し、`capture.mjs` で画像を撮り直す） |

- 図と説明には、「未実装」「予定」のような、まだできていないことの印を残しません。
