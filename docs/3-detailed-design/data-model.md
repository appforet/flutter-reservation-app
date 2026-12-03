# 詳細設計書: データモデル

この文書で分かること: Firestore のコレクションのつながりと、それぞれを誰が読み書きできるか。理由の番号の読み方と、食い違ったときにどちらを正とするかは、[architecture.md](architecture.md) の冒頭にあります。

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
