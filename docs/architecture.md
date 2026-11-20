# 設計資料

開発者・PM 向けに、いまの実装の構成・データ・処理の順番を、図と短い説明でまとめた資料です。

## 1. 読む人ごとの案内

| 知りたいこと | 読む資料 |
| --- | --- |
| アプリの使い方（どんな画面で、どう予約するか） | `/client/` の 2 つの資料: [仕様の説明資料](../web/client/reservation-overview.html)（Hosting の `/client/reservation-overview.html`）と [画面遷移図](../web/client/screen-flow.html)（Hosting の `/client/screen-flow.html`） |
| 要件と、決めた理由 | [Issue #1（予約管理アプリ MVP）](https://github.com/appforet/flutter-reservation-app/issues/1) |
| 公開とリセットの運用の手順 | README の [本番の準備と公開](../README.md#本番の準備と公開リポジトリの所有者が行う)・[毎日のリセットを有効にする](../README.md#毎日のリセットを有効にする)・[割り切った点](../README.md#割り切った点) |
| 実際の案件でのリリースと鍵の管理の設計 | [docs/release-operations.md](release-operations.md)（このプロジェクトでは実施していない） |

- この資料は、「いまの実装がどうなっているか」の図と短い説明の正本です。Issue #1 と食い違ったときは、コードに合っているほうを正とします。
- 決めた理由は書き写しません。[Issue #1](https://github.com/appforet/flutter-reservation-app/issues/1) の番号付きの項目を「技術的な決定 4」のように番号で示します。
- 画面遷移図は、この資料には載せません。上の [画面遷移図](../web/client/screen-flow.html) のページを見てください。

## 2. 全体の構成とデータの流れ

未作成。作業項目 #30（全体の構成図・毎日のリセットのシーケンス図・仕上げ）で書く。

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
    dateOverride["休業日"] {
        string date PK "日本時間の日付 yyyy-MM-dd"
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
    store ||--o{ dateOverride : "持つ"
    store ||--o{ reservation : "持つ"
    staffMember ||--o{ slot : "30 分ごとに持つ"
    staffMember ||--o{ reservation : "担当する"
    menu ||--o{ reservation : "予約される"
    reservation ||--o{ slot : "時間を占有する"
```

- 予約は担当者の下ではなく、店舗の下に置きます（技術的な決定 47）。
- 占有の記録は、予約が占有する時間を 30 分ずつに分けたものです。担当者の下に置き、ID を開始時刻にして、同じ担当者の同じ時間に 1 件しか存在できないようにします（技術的な決定 3・48）。キャンセルした予約の占有の記録は消します（技術的な決定 4）。
- お客さんのコレクションは作りません。予約に、予約した時点のお客さんのお名前を写して持ちます（技術的な決定 49）。メニューの名前・料金も、予約に写して持ちます。

### コレクションごとの項目と、誰が読める・書けるか

- 型は Firestore の型で書きます。型の出どころは、技術的な決定 47〜49 と、初期データを書く開発者用スクリプト（[tool/firebase/src/](../tool/firebase/src/)）です。どちらからも決まらない項目は「未定（#N で決まる）」と書いています。
- 「誰が読める」「誰が書ける」は、[firestore.rules](../firestore.rules) にあるルールだけを書いています。ルールがまだないところは「未実装（#N で追加）」と書いています。ルールがないパスは、アプリからは読むことも書くこともできません。
- 文字数などの入力値の細かい制限は、ここには書きません。[firestore.rules](../firestore.rules) を見てください。
- 開発者用スクリプト（Admin SDK）は、ルールに関係なくすべてを読み書きします（初期データの投入・リセット・スタッフの役割の付与。技術的な決定 19）。

#### 店舗 `stores/{storeId}`（アプリでの実装: なし。開発者用スクリプトが書く）

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `name` | string | 店舗名 |

| 誰が読める | 誰が書ける |
| --- | --- |
| ログイン済みの人（1 件ずつの読み取りだけ） | アプリからは書けない |

#### メンバー `stores/{storeId}/members/{uid}`（アプリでの実装: [firestore_member_repository.dart](../lib/features/auth/data/firestore_member_repository.dart)。読むだけ）

ID はアカウント（Firebase Auth）の ID です。ドキュメントがあり `role` が `staff` のときにスタッフとして扱い、それ以外（ドキュメントがないときを含む）はお客さんとして扱います（技術的な決定 10）。アプリは、サーバーから読んだ結果だけで役割を決めます（オフラインのときに端末のキャッシュから流れる結果は使いません）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `role` | string | `staff` |

| 誰が読める | 誰が書ける |
| --- | --- |
| 本人（自分のドキュメントだけ） | アプリからは書けない |

#### 担当者 `stores/{storeId}/staffMembers/{staffMemberId}`（アプリでの実装: [firestore_availability_repository.dart](../lib/features/reservation/data/firestore_availability_repository.dart)。読むだけ）

MVP では 1 人だけです（技術的な決定 54）。アプリは `isActive` が true の担当者を ID の順で読み、先頭の 1 人を予約の担当者にします（お客さんは担当者を選びません。要件 15）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `displayName` | string | 表示名 |
| `isActive` | boolean | 予約の対象にするか |

| 誰が読める | 誰が書ける |
| --- | --- |
| ログイン済みの人 | 作成・変更: その店舗のスタッフ<br>削除: できない（予約と占有の記録が参照するため、`isActive` を false にする） |

#### 占有の記録 `stores/{storeId}/staffMembers/{staffMemberId}/slots/{slotId}`（アプリでの実装: [firestore_availability_repository.dart](../lib/features/reservation/data/firestore_availability_repository.dart) が読む。[firestore_reservation_repository.dart](../lib/features/reservation/data/firestore_reservation_repository.dart) が予約と一緒に作り、キャンセルと一緒に消す）

ID は、その 30 分の開始時刻を Unix 時間の秒数で表した文字列です（技術的な決定 48）。お客さんの名前などは入れません（技術的な決定 5）。日時選択は、予約できる期間（翌日〜今日の 30 日後）の分を `startAt` の範囲でまとめて購読し、空き枠を計算します（[slot_availability.dart](../lib/features/reservation/domain/slot_availability.dart)）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `startAt` | timestamp | 30 分の開始時刻 |
| `reservationId` | string | この時間を占有する予約の ID |

| 誰が読める | 誰が書ける |
| --- | --- |
| ログイン済みの人 | 作成: 予約本体と同じ書き込みの中でだけ。予約の持ち主がログイン中のアカウントで、パスの担当者が予約の `staffMemberId` と同じで、時刻がその予約の占有する時間の中の 30 分の区切りにあるとき（技術的な決定 51）<br>更新: できない<br>削除: 予約本体のキャンセルと同じ書き込みの中でだけ。記録が指す予約がその書き込みで「予約済み」から「キャンセル済み」になり、パスの担当者が予約の `staffMemberId` と同じで、消す人がその予約の持ち主かその店舗のスタッフのとき（技術的な決定 51） |

#### メニュー `stores/{storeId}/menus/{menuId}`（アプリでの実装: [firestore_menu_repository.dart](../lib/features/menu/data/firestore_menu_repository.dart)。読み書き）

アプリは `createdAt` の順に全件を読み、`isPublished` が true のものだけをお客さんに出します（`where` と `orderBy` を別の項目にかけると複合インデックスが要るため、絞り込みは読んだあとに行います）。スタッフのメニュー一覧には、非公開のものも含めてすべてを出します。

スタッフのメニューの追加・編集は、1 回のトランザクションで、メニューを読んでから書きます（技術的な決定 9）。追加の画面は、開いたときに ID を 1 回だけ決め（自動で振られる ID と同じ形）、保存のやり直しでも同じ ID に書きます。時間切れで失敗と出たのに実は届いていたときに、同じメニューが 2 つできないようにするためです。メニューがなければ `createdAt` をサーバーの時刻にして作り、あれば `createdAt` を読んだ値のまま、ドキュメントを丸ごと書き換えます（ルールが許さない項目は消えます）。画像を選んでいないときは、保存済みの `imageKey` を残します。メニューの削除はありません（要件 55）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `name` | string | メニューの名前 |
| `durationMinutes` | number | 所要時間（分）。30・60・90・120 のどれか |
| `priceYen` | number | 料金（円、税込） |
| `isPublished` | boolean | 公開中か。非公開のメニューはお客さんに表示しない |
| `createdAt` | timestamp | 追加した日時。並び順に使う |
| `imageKey` | string（任意） | メニューの画像の種類。`full_body`・`shoulder_neck`・`lower_back`・`legs`・`stretch` のどれか。ない、またはアプリが知らない値のときは既定の画像を出す。画像との対応はアプリの `MenuImage`（[lib/features/menu/domain/menu_image.dart](../lib/features/menu/domain/menu_image.dart)）が持つ。ルールで 5 つの値に限り、一度付けたら消せない（既定の画像に戻せない。#33 要件 21） |

| 誰が読める | 誰が書ける |
| --- | --- |
| ログイン済みの人（非公開のメニューも読める。画面に出さないのはアプリの側で行う） | 作成: その店舗のスタッフ。ID が英数字・`_`・`-` の 40 文字まで（自動で振られる ID が収まる形）で、`createdAt` がサーバーの時刻のもの<br>変更: その店舗のスタッフ。`createdAt` を変えず、`imageKey` を持つメニューから `imageKey` を消さないもの<br>どちらも、項目は上の表のものだけで、`name` は空でない 30 文字まで、`durationMinutes` は 30・60・90・120 のどれか、`priceYen` は 0 以上の整数、`imageKey` は 5 つの値のどれか<br>削除: できない |

#### 営業時間 `stores/{storeId}/settings/businessHours`（アプリでの実装: [firestore_store_settings_repository.dart](../lib/features/store_settings/data/firestore_store_settings_repository.dart)。読み書き）

曜日ごとの営業時間を、1 つのドキュメントに持ちます。ドキュメントがないとき、または曜日の項目がないときは、アプリはその曜日を定休日として扱います。スタッフの営業時間の画面は、月〜日のすべて（定休日の曜日も時刻を持つ）を、1 回のトランザクションでまとめて書きます（技術的な決定 9）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `monday`〜`sunday` | map | 曜日ごとの営業時間。中身は次の 3 項目 |
| `<曜日>.isOpen` | boolean | 営業するか（false なら定休日） |
| `<曜日>.openTime` | string | 開始時刻（`"10:00"` の形。営業する曜日は 30 分単位） |
| `<曜日>.closeTime` | string | 終了時刻（`"19:00"` の形。営業する曜日は 30 分単位で、開始時刻より後） |

| 誰が読める | 誰が書ける |
| --- | --- |
| ログイン済みの人 | 作成・変更: その店舗のスタッフ（月〜日のすべてがそろい、各曜日の時刻が `"HH:mm"` の形のものだけ。営業する曜日は、時刻が 30 分単位で、終了が開始より後）<br>削除: できない |

#### 休業日 `stores/{storeId}/dateOverrides/{yyyy-MM-dd}`（アプリでの実装: [firestore_store_settings_repository.dart](../lib/features/store_settings/data/firestore_store_settings_repository.dart)。読み書き）

ID は日本時間の日付です。日時選択は予約できる期間（翌日〜今日の 30 日後）の分を、お客さんのホームは今日〜今日の 30 日後の分を、スタッフの休業日の画面は今日以降の分を、`date` の範囲で購読します。将来「特定の日だけ営業時間を変える」ときは、同じドキュメントに項目を足します（技術的な決定 47）。スタッフの休業日の画面は、1 日ずつ 1 回のトランザクションで追加・削除します。過去の日付（日本時間の今日より前）を追加できないことは、アプリとルールの両方で確かめます。ルールは、端末の時計とサーバーの時刻のずれで拒否しないよう、1 時間前の時刻の日付を「今日」とします（日本時間の 0:00〜1:00 は前日も追加できます）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `date` | string | 日本時間の日付。ID と同じ文字列 |
| `isClosed` | boolean | 休業日か。MVP では常に `true` |

| 誰が読める | 誰が書ける |
| --- | --- |
| ログイン済みの人 | 作成・変更: その店舗のスタッフ（ID が存在する日付の `yyyy-MM-dd` の形で日本時間の今日（1 時間の余裕あり）以降、`date` が ID と同じ、`isClosed` が `true` のものだけ）<br>削除: その店舗のスタッフ（過ぎた休業日も削除できる） |

#### 予約 `stores/{storeId}/reservations/{reservationId}`（アプリでの実装: [firestore_reservation_repository.dart](../lib/features/reservation/data/firestore_reservation_repository.dart) が作成・キャンセルと、お客さんの自分の予約の読み込み（確定の前の数え上げと予約一覧）、スタッフの予約一覧の日付ごとの読み込み、スタッフの設定の保存の前の数え上げを行う）

予約 ID はアプリが `doc().id` で先に決め、予約本体と所要時間ぶんの占有の記録を 1 回の `runTransaction` で書きます（技術的な決定 4・56）。トランザクションの中で占有の記録がすでにあれば、何も書かずに「枠の競合」にします。ただし、占有の記録がすべて同じ予約 ID を指しているときは、前の確定（15 秒のタイムアウトのあとに成立したもの）でできた予約なので、何も書かずに成功とします。同じ内容で確定し直すときは同じ ID で送るので、予約は 2 件になりません。

お客さんの予約一覧は、`customerUid` が自分のものを、キャンセル済み・過去のものも含めてすべて購読します（1 つの項目の条件なので、複合インデックスは使いません）。「これからの予約」（予約済みで、開始時刻が今より後）と「過去の予約・キャンセル済み」に分けて並べるのは、アプリが行います（[customer_reservation_list.dart](../lib/features/reservation/domain/customer_reservation_list.dart)）。

スタッフの予約一覧は、選んだ日（日本時間）の 0:00 から翌日の 0:00 より前までに `startAt` がある予約を、担当者・お客さんをまたいで、キャンセル済みのものも含めて、`startAt` の順に 1 回のクエリで購読します（技術的な決定 47。範囲の条件と並べ替えが `startAt` だけなので、複合インデックスは使いません。範囲は [reservation_day_range.dart](../lib/features/reservation/domain/reservation_day_range.dart)）。予約に写した `customerName` をお名前として出します（技術的な決定 49）。「キャンセル」を出すのは「これからの予約」（予約済みで、開始時刻が今より後）だけで、当日の予約にも出します（[cancellation_deadline.dart](../lib/features/reservation/domain/cancellation_deadline.dart) の `canStaffCancel`）。

確定の直前に、アプリは次の 3 つを同時に読みます。

- メニュー: 名前・所要時間・料金が選んだときと同じで、公開中かを確かめる。
- 自分の「これからの予約」: `customerUid`・`status`・`startAt` の複合インデックスを使い、4 件まで読んで、同時 3 件の上限を数える（技術的な決定 7）。
- 予約を受け付ける担当者。

スタッフが営業時間を保存する前と、休業日を追加する前には、`status` が `booked` の予約を、`status`・`endAt` の複合インデックスで担当者をまたいでサーバーから読みます（技術的な決定 47）。営業時間の保存では `endAt` が今より後のものを、休業日の追加では `endAt` がその日の 0:00（今日なら今）より後で翌々日の 0:00 より前のものを読みます。あわせて、いま保存されている営業時間と今日以降の休業日を読みます（こちらは購読の最初の値を使うので、キャッシュから届くことがあります）。そのうち開始時刻が今より後で、変更によって新しく営業時間の外・定休日・休業日にかかる予約（変更の前からかかっていたものは除く）を数え、1 件以上なら確認を出します（要件 53）。これらの読み込みに失敗したときは、保存しません。予約は自動ではキャンセルも変更もしません（要件 52）。

| 項目 | 型 | 説明 |
| --- | --- | --- |
| `customerUid` | string | 予約したお客さんのアカウントの ID |
| `customerName` | string | 予約した時点のお客さんのお名前（技術的な決定 49） |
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
| お客さん（自分の予約だけ）<br>その店舗のスタッフ（すべての予約） | 作成: お客さん（スタッフのアカウントではない）が自分の予約だけ。`status` が `booked`、`menuName`・`durationMinutes`・`priceYen` がメニューと同じでメニューが公開中、担当者が存在して `isActive` が true、`endAt` が `startAt` に所要時間を足した値、所要時間ぶんの占有の記録が同じ書き込みの中で作られてこの予約を指す（技術的な決定 50）。項目は上の表の `cancelledAt`・`cancelledBy` を除くものだけ<br>キャンセル（変更）: `status` を `booked` から `cancelled` にし、`cancelledAt`（サーバーの時刻）と `cancelledBy` を書くことだけ（ほかの項目は変えられない）。お客さんは自分の予約を予約日の 0:00（日本時間）より前まで `cancelledBy: customer` で、その店舗のスタッフは開始時刻より前まで `cancelledBy: staff` で（技術的な決定 51）<br>削除: できない |

## 4. シーケンス図

### 予約の確定と二重予約の防止

この図で分かること: A さんと B さんがほぼ同時に同じ時間を確定しても、予約が入るのは先に書き込めた A さんだけで、B さんは「枠の競合」で日時選択に戻ること。場面は [仕様の説明資料](../web/client/reservation-overview.html) の「同時に同じ時間が予約されたら」と同じです。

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
    A->>FS: トランザクションを始め、14:00 からの占有の記録を読む
    FS-->>A: 占有の記録はない
    B->>FS: トランザクションを始め、14:00 からの占有の記録を読む
    FS-->>B: 占有の記録はない
    A->>FS: 予約本体と、所要時間ぶんの占有の記録を 1 回で書く
    FS->>R: 書き込んでよいか
    R-->>FS: よい（自分の予約で、占有の記録がこの予約を指している）
    FS-->>A: 成功
    Note over A: 「予約が完了しました」（完了画面へ）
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
    Note over B: 「この時間は他の予約が入りました。別の時間をお選びください」<br/>選んでいたメニューと日付のまま、日時選択に戻る
```

- 予約 ID は、トランザクションの前にアプリが決め、占有の記録の `reservationId` に入れて書きます（技術的な決定 56）。
- B さんの書き込みがどちらの経路で拒否されるか（読んだあとの変化か、セキュリティルールか）は、Firestore のサーバーの中の順番によるので、図には両方を描いています。どちらでも何も書かれず、B さんの画面の結果は同じです。
- 占有の記録は ID が開始時刻なので、同じ担当者の同じ時間に 1 件しか存在できません。予約本体と占有の記録は 1 回のトランザクションで書くので、片方だけが残ることもありません（技術的な決定 3・4）。
- セキュリティルールは、占有の記録を作るのを予約本体と同じ書き込みの中でだけ許し、すでにある占有の記録を書き換えることを許しません（技術的な決定 50・51）。アプリを通さずに書いても二重予約は作れず、ルールに拒否されたとき（`permission-denied`）も、アプリは「枠の競合」として扱います（技術的な決定 52 の表）。
- 15 秒のタイムアウトのあとにもう一度確定するときは、同じ予約 ID で送り直します。前の確定が成立していて、占有の記録がすべてその ID を指していれば、何も書かずに成功とします（予約は 2 件になりません）。
- 「翌日から 30 日先まで」「同時に 3 件まで」「営業時間内」は、確定の前にアプリが確かめるだけで、セキュリティルールでは保証しません（技術的な決定 7。割り切った点は [README の「割り切った点」](../README.md#割り切った点)）。
- キャンセルも、状態の変更と占有の記録の削除を 1 回のトランザクションで行います（次の「予約のキャンセル」）。

関係するコード: [firestore_reservation_repository.dart](../lib/features/reservation/data/firestore_reservation_repository.dart)（トランザクション）・[reservation_confirm_controller.dart](../lib/features/reservation/presentation/reservation_confirm_controller.dart)（予約 ID の決定と確定の前の確かめ）・[reservation_confirm_page.dart](../lib/features/reservation/presentation/reservation_confirm_page.dart)（日時選択に戻す）・[firestore_write.dart](../lib/core/firebase/firestore_write.dart)（失敗の変換）・[firestore.rules](../firestore.rules)（`slots` と `reservations` のルール）

### 予約のキャンセル

この図で分かること: お客さんが予約一覧で「キャンセルする」を押すと、予約の状態の変更と占有の記録の削除が 1 回の書き込みで行われ、その時間がすぐに空き枠に戻ること（要件 40、技術的な決定 4）。

```mermaid
sequenceDiagram
    autonumber
    actor U as お客さん
    participant App as アプリ（予約一覧）
    participant FS as Firestore（トランザクション）
    participant R as セキュリティルール

    U->>App: 前日までの予約の「キャンセル」を押す
    App-->>U: 「この予約をキャンセルしますか？」
    U->>App: 「キャンセルする」を押す
    Note over App: 端末の時計で、予約日の 0:00（日本時間）より前かを確かめる。<br/>過ぎていたら何も書かず、「当日のキャンセルは店舗へお電話ください」に替える
    App->>FS: トランザクションを始め、予約本体を読む
    FS-->>App: 予約済み（担当者・開始時刻・所要時間）
    App->>FS: 所要時間ぶんの占有の記録を読む
    FS-->>App: この予約を指す占有の記録
    App->>FS: 予約を「キャンセル済み」にし（cancelledAt・cancelledBy: customer）、<br/>この予約を指す占有の記録を消す。1 回で書く
    FS->>R: 書き込んでよいか
    alt 予約日の 0:00 より前で、自分の予約
        R-->>FS: よい（変えたのは 3 つの項目だけ。消す記録が、この書き込みでキャンセル済みになる予約を指す）
        FS-->>App: 成功
        Note over App: 元の画面のまま「キャンセルしました」。<br/>予約は「過去の予約・キャンセル済み」に移る
    else 予約日の 0:00 を過ぎていた（端末の時計の遅れなど）
        R-->>FS: だめ
        FS-->>App: 拒否（permission-denied）。何も書かない
        alt 端末の時計で、期限まで 1 分以内か、もう過ぎている
            Note over App: 期限を過ぎたための失敗として、画面を移動せずに<br/>「保存できませんでした。…」（要件 59）
        else 期限まで 1 分より前（端末の時計が大きく遅れているなど）
            Note over App: 認証の失効として、ログイン画面に戻す（技術的な決定 52）
        end
    end
```

- 予約がすでに同じ役割（お客さん）でキャンセル済みなら、何も書かずに成功とします。15 秒のタイムアウトのあとに前のキャンセルが成立していた場合に、もう一度押しても失敗にしないためです。確認の間に別の役割（スタッフ）がキャンセルしていたときは、何も書かずに失敗にし、「保存できませんでした。…」を出します（一覧には「キャンセル済み（スタッフ）」が出ます）。
- 消すのは、読んだ占有の記録のうち、この予約を指すものだけです。占有の記録は同時に読みます。
- スタッフのキャンセル（スタッフの予約一覧）も、同じ確認のダイアログとリポジトリの処理を `cancelledBy: staff` で使います。アプリとルールの両方で、開始時刻より前（当日も可）かを確かめます。お客さんへの通知は送りません（要件 47）。確認の間にお客さんがキャンセルしていたときは、上と同じく失敗として出します。期限の近くでルールに拒否されたときの扱い（図の最後の分かれ道）も、お客さんと同じで、期限を開始時刻として判定します。
- 失敗・15 秒のタイムアウトでは、画面を移動せずに「保存できませんでした。…」を出します（要件 59）。
- ルールは、書き込みが届いた時点のサーバーの時刻で期限を確かめるので、端末の時計で期限の前に押しても、届いた時点で過ぎていれば拒否されます（`permission-denied`）。拒否は技術的な決定 52 では認証の失効ですが、端末の時計で期限まで 1 分以内（またはもう過ぎている）のときは、期限を過ぎたための失敗とみなして「保存できませんでした。…」を出します（[cancellation_deadline.dart](../lib/features/reservation/domain/cancellation_deadline.dart) の `isNearCancelDeadline`）。1 分は、15 秒のタイムアウトと端末の時計の少しのずれを見込んだ幅です。「キャンセル」は、端末の時計で期限を過ぎた時点で消えます。

関係するコード: [customer_reservations_page.dart](../lib/features/reservation/presentation/customer_reservations_page.dart)（確認と結果の表示）・[staff_reservations_page.dart](../lib/features/staff_reservation/presentation/staff_reservations_page.dart)（スタッフの確認と結果の表示）・[reservation_canceller.dart](../lib/features/reservation/presentation/reservation_canceller.dart)（期限の確かめと、期限の近くの拒否の扱い。お客さんとスタッフで共通）・[cancellation_deadline.dart](../lib/features/reservation/domain/cancellation_deadline.dart)（キャンセルの期限）・[firestore_reservation_repository.dart](../lib/features/reservation/data/firestore_reservation_repository.dart)（トランザクション）・[firestore.rules](../firestore.rules)（`reservations` の `update` と `slots` の `delete`）

### ログインと役割による画面の振り分け

この図で分かること: ログインのあと、アプリがメンバーのドキュメントを読んで役割を決め、お客さんとスタッフを別の最初の画面へ振り分けること。役割が分かるまでは行き先を決めないこと（技術的な決定 28）。

```mermaid
sequenceDiagram
    autonumber
    actor U as 使う人
    participant App as アプリ（ルーター）
    participant Auth as Firebase Auth
    participant M as Firestore（メンバー）

    alt お試しのお客さん（匿名ログイン）
        U->>App: ログイン画面で「お客さんとして試す」を押す
        App->>Auth: 匿名でログインする
        Auth-->>App: ログイン状態（匿名のアカウント）
        Note over App: 役割が分かるまで進行表示を出し、行き先を決めない
        par お名前の保存と役割の読み込みは、互いを待たずに進む
            App->>Auth: 自動で付けたお名前を表示名に保存する
        and
            App->>M: 自分のメンバーのドキュメントを読む
            M-->>App: ドキュメントはない（サーバーで確かめた結果）
        end
        App-->>U: お客さんとして、お客さんのホーム（/home）へ
    else デモ用スタッフ
        U->>App: ログイン画面で「スタッフとして試す」を押す
        App->>Auth: デモ用スタッフアカウントでログインする
        Auth-->>App: ログイン状態（デモ用スタッフのアカウント）
        Note over App: 役割が分かるまで進行表示を出し、行き先を決めない
        App->>M: 自分のメンバーのドキュメントを読む
        M-->>App: role が staff のドキュメントがある
        App-->>U: スタッフとして、スタッフの予約一覧（/staff/reservations）へ
    else ログインしていない人が URL を直接開いた
        U->>App: お客さんやスタッフの画面の URL（例: /staff/settings）を開く
        Note over App: 保存されたログイン状態が分かるまで進行表示を出す
        App->>Auth: 保存されたログイン状態を確かめる
        Auth-->>App: ログインしていない
        App-->>U: ログイン画面（/login）へ
    end
```

- メンバーのドキュメントは、サーバーから読んだ結果だけで役割を決めます。オフラインのときに端末のキャッシュから流れる「ドキュメントなし」で、スタッフをお客さんと決めてしまわないためです。15 秒で読めなければ読み込みの失敗にします（技術的な決定 10・28・52）。
- 行き先の振り分けは、ルーターの 1 か所（`redirect`）で行います。お客さんがスタッフの URL を開いたとき、スタッフがお客さんの URL を開いたとき、一覧にない URL を開いたときの移り先は、[Issue #1](https://github.com/appforet/flutter-reservation-app/issues/1) の要件 66 の表と、コードの [app_redirect.dart](../lib/core/routing/app_redirect.dart) に従います（お客さんの最初の画面は、#33 要件 7 でお客さんのホームになりました）。
- ログインしていない人が URL を直接開いたときはログイン画面に移し、ログインのあとは役割ごとの最初の画面に進みます。開こうとしていた URL には戻しません（要件 68）。
- 予約の流れの 2〜4 の画面を URL から直接開いたときは、メニュー選択に戻します（要件 67）。

関係するコード: [login_controller.dart](../lib/features/auth/presentation/login_controller.dart)（お試しのログイン）・[firebase_auth_repository.dart](../lib/features/auth/data/firebase_auth_repository.dart)（ログインとお名前の保存）・[app_session_provider.dart](../lib/features/auth/presentation/app_session_provider.dart)（ログイン状態と役割）・[firestore_member_repository.dart](../lib/features/auth/data/firestore_member_repository.dart)（メンバーの読み込み）・[app_redirect.dart](../lib/core/routing/app_redirect.dart)・[app_router.dart](../lib/core/routing/app_router.dart)（振り分け）

### 毎日のリセット

未作成。作業項目 #30（全体の構成図・毎日のリセットのシーケンス図・仕上げ）で書く。

## 5. 図を直すルール

次のどれかを変える PR では、同じ PR で該当する図も直します。

| 変えるもの | 直す図 |
| --- | --- |
| Firestore のコレクション・項目・型、`firestore.rules` の読み書きの条件 | データモデル |
| 予約の確定・キャンセルの書き込みの順番、ログインと振り分けの流れ、リセットのスクリプトや定期実行 | 該当するシーケンス図 |
| 層の分け方（画面・状態管理・リポジトリ）、CI のジョブ、開発者用スクリプトの種類 | 全体の構成 |
| デザイン案の画面の追加・削除・名前の変更、画面のつながり | 画面遷移図（生成し直す） |

- レビュー（`/code-review`）のときに、この表に当たる変更があれば、図の中身がコードと合っているかも見ます。
- データモデルの「未実装」「未定」の欄と「予定」の印、シーケンス図の章の「（#N で実装）」の印は、該当する作業項目の PR が直します。
