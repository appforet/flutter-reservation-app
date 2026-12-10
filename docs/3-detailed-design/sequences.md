# 詳細設計書: シーケンス図

この文書で分かること: 予約の確定・キャンセル、ログインと振り分け、毎日のリセットで、どの順番で何を読み書きするか。理由の番号の読み方と、食い違ったときにどちらを正とするかは、[architecture.md](architecture.md) の冒頭にあります。

## 予約の確定と二重予約の防止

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

関係するコード: [reservation_service.dart](../../lib/features/reservation/application/reservation_service.dart)・[reservation_repository.dart](../../lib/features/reservation/data/reservation_repository.dart)・[reservation_confirmation.dart](../../lib/features/reservation/presentation/reservation_confirmation.dart)・[firestore.rules](../../firestore.rules)

## 予約のキャンセル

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

## ログインと役割による画面の振り分け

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
- 振り分けは URL を見ます。予約の流れの日時選択と内容の確認は、メニュー選択の上に積んで開き、URL が変わらないので、ブラウザの「戻る」で履歴から戻した重なりは、同じ決まりで、いちばん上の画面も確かめます。
- 振り分けで移すときは、履歴に足さずに、移る前の項目と置き換えます。ブラウザの「戻る」で、今は開けない画面（ログアウトのあとのお客さんの画面、完了のあとの予約の流れの日時選択・内容の確認など）の履歴に戻したときも同じです。URL で移すときも、予約の流れの積んだ画面で移すときも同じです（足すと、その前のページに戻れなくなります）。
- ログインしていない人が URL を直接開くと、ようこそに移します。ログインのあとは、開こうとしていた URL には戻しません（要件 68）。
- 15 秒で読めない・通信できないときは、再試行とログアウトの画面を出します（技術的な決定 52、#134 要件 29）。
- 「ログインする」（アカウント登録では、アカウントを作る）が 15 秒で終わらないときは、失敗を出して、もう一度押せるようにします。あとで成功したら、図のとおりに進みます（#273）。
- プロフィールは、お試しのお客さんは自動のお名前（ゲスト A1B2 など）から、アカウント登録では登録の入力から作ります（#134 技術的な決定 6）。

関係するコード: [app_session_provider.dart](../../lib/features/auth/application/app_session_provider.dart)・[app_redirect.dart](../../lib/core/routing/app_redirect.dart)・[profile_repository.dart](../../lib/features/profile/data/profile_repository.dart)・[member_repository.dart](../../lib/features/auth/data/member_repository.dart)

## 毎日のリセット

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
