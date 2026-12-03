# 整体院の予約アプリ（Flutter × Firebase）

[![CI](https://github.com/appforet/flutter-reservation-app/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/appforet/flutter-reservation-app/actions/workflows/ci.yml)
[![coverage](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fappforet%2Fflutter-reservation-app%2Fbadges%2Fcoverage.json)](docs/4-test/test-plan.md#1-テストの種類)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

1 人で営業している整体院（架空の 1 店舗）のための予約アプリです。お客さんはメニューと空き枠を選んで予約・キャンセルでき、スタッフは予約の一覧と、営業時間・休業日・メニューを管理できます。
Web・iOS・Android を同じ Flutter のコードで作り、データは Firebase（無料プラン）に置いています。公開しているのは Web 版だけで、スマホ版はストアに出していません（開発者がシミュレータで動きを確かめています）。

## デモ

**[https://flutter-reservation-app-cfe3b.web.app/](https://flutter-reservation-app-cfe3b.web.app/)**（Web 版）

- 登録は要りません。最初の画面の「ログイン」から、「お客さんとして試す」（自分専用の匿名アカウント）か「スタッフとして試す」（共用のデモ用アカウント）で入れます。
- データは毎日、夜中から朝のあいだ（日本時間）に初期状態に戻ります。デモ用スタッフアカウントからお客さんのプロフィールを読めるので、本物の情報は入れないでください。

## スクリーンショット

<table>
<tr><th colspan="4">ログインしていない人</th></tr>
<tr><th>ようこそ</th><th>ログイン</th><th>アカウント登録</th><th>お店の情報</th></tr>
<tr>
<td valign="top" align="center"><img src="docs/screenshots/guest-welcome.png" width="200" alt="ようこそ。アカウントを作成・ログイン・登録せずにお店の情報を見る"></td>
<td valign="top" align="center"><img src="docs/screenshots/guest-login.png" width="200" alt="ログイン。メールアドレスとパスワード、お客さんとして試す"></td>
<td valign="top" align="center"><img src="docs/screenshots/guest-signup.png" width="200" alt="アカウント登録。姓・名・セイ・メイ・電話番号・メールアドレス・パスワード・生年月日。公開デモでは新規登録を受け付けていないので、登録するは押せない"></td>
<td valign="top" align="center"><img src="docs/screenshots/guest-shop.png" width="200" alt="お店の情報。営業時間・定休日・住所・電話番号と、電話する・予約する"></td>
</tr>
<tr><th colspan="4">お客さん: 予約する</th></tr>
<tr><th>メニュー選択</th><th>日時選択</th><th>内容の確認</th><th>予約完了</th></tr>
<tr>
<td valign="top" align="center"><img src="docs/screenshots/customer-menu.png" width="200" alt="メニュー選択。名前・所要時間・料金のメニューから 1 つを選ぶ"></td>
<td valign="top" align="center"><img src="docs/screenshots/customer-datetime.png" width="200" alt="日時選択。今日から 7 日の空き枠の表（◎・×・休・電話の印）で時間を選ぶ"></td>
<td valign="top" align="center"><img src="docs/screenshots/customer-confirm.png" width="200" alt="内容の確認。日時・メニュー・料金・お名前と、予約を確定するボタン"></td>
<td valign="top" align="center"><img src="docs/screenshots/customer-complete.png" width="200" alt="予約完了。ご予約が確定しました、日時とメニュー"></td>
</tr>
<tr><th colspan="4">お客さん: 予約を確かめる</th></tr>
<tr><th>ホーム</th><th>マイページ</th><th>予約詳細</th><th>プロフィール編集</th></tr>
<tr>
<td valign="top" align="center"><img src="docs/screenshots/customer-home.png" width="200" alt="ホーム。次回のご予約・予約する・メニューと、下のタブ"></td>
<td valign="top" align="center"><img src="docs/screenshots/customer-mypage.png" width="200" alt="マイページ。お名前と会員番号、ご予約中・予約履歴・プロフィール編集・ログアウト"></td>
<td valign="top" align="center"><img src="docs/screenshots/customer-reservation-detail.png" width="200" alt="予約詳細。日時・メニュー・料金・お店と、キャンセルの期限、予約をキャンセルする"></td>
<td valign="top" align="center"><img src="docs/screenshots/customer-profile.png" width="200" alt="プロフィール編集。デモでは本物の情報を入れないようにとの注意書きと、お名前・電話番号・生年月日・お身体について"></td>
</tr>
<tr><th colspan="4">スタッフ</th></tr>
<tr><th>管理者のホーム</th><th>予約一覧</th><th>営業時間・予約枠</th><th>メニュー管理</th></tr>
<tr>
<td valign="top" align="center"><img src="docs/screenshots/staff-home.png" width="200" alt="管理者のホーム。本日の予約・今週の予約・本日の空き、本日のスケジュール、管理メニュー"></td>
<td valign="top" align="center"><img src="docs/screenshots/staff-reservations.png" width="200" alt="予約一覧。週の日付の切り替え、状態での絞り込み、選んだ日の予約とキャンセル"></td>
<td valign="top" align="center"><img src="docs/screenshots/staff-schedule.png" width="200" alt="営業時間・予約枠。曜日ごとの営業時間と定休日のスイッチ、保存する"></td>
<td valign="top" align="center"><img src="docs/screenshots/staff-menus.png" width="200" alt="メニュー管理。新しいメニューを登録と、メニューの一覧"></td>
</tr>
</table>

画面はスマホの幅（390）で作っており、Web 版を広い画面で開くと、中央に同じ幅で表示します。画像はテストの偽物のデータで撮っています（[撮り直し方](docs/development/development.md#7-readme-のスクリーンショット)）。公開デモでは新規登録を受け付けていないので、アカウント登録の「登録する」は押せません（「お客さんとして試す」で入れます）。

## 主な機能

**お客さん**

- メニューを選び、週の表の空き枠から日時を選んで予約する
- ホームで次回の予約を、マイページで予約中・履歴を見る。キャンセル受付期限（既定は前日まで）までなら自分でキャンセルする
- お名前・電話番号などのプロフィールを直す。お店の営業時間・定休日・電話番号を見る

**スタッフ**

- 本日・今週の予約の件数と空き枠を見る。週を切り替えて日ごとの予約を見て、キャンセルする
- 曜日ごとの営業時間・定休日・休業日、予約枠の間隔・予約を受け付ける期間などを設定する
- メニューを登録・編集・削除する

**二重予約を防ぐ仕組み**

予約が占める時間を 30 分ごとの「占有の記録」として、開始時刻をドキュメント ID にして書きます。予約と占有の記録を 1 回のトランザクションで書くので、2 人がほぼ同時に同じ時間を確定しても、成功するのは 1 人だけです。セキュリティルールでも同じ決まりを確かめるので、アプリを通さずに API を呼んでも二重予約は作れません。Cloud Functions は使っていません（[シーケンス図](docs/3-detailed-design/sequences.md#予約の確定と二重予約の防止)）。

詳しい決まりは [要件定義](docs/1-requirements/requirements.md) に、画面のつながりは [画面遷移図](docs/2-basic-design/screen-flow.md) にあります。

## 技術スタック

| 項目 | 使っているもの |
| --- | --- |
| アプリ | Flutter 3.47.5（`.fvmrc` で固定）・Dart。Web・iOS・Android |
| 状態管理・画面の移動 | Riverpod（コード生成）・go_router |
| データ | Firebase Auth（メールアドレスとパスワード・匿名）・Cloud Firestore・Firebase Hosting |
| 開発者用のスクリプト・ルールのテスト | Node.js（TypeScript）・Firebase Admin SDK・`@firebase/rules-unit-testing` |
| CI・定期実行 | GitHub Actions |

## はじめかた

[fvm](https://fvm.app/)・Node.js 24.12 以上・Java 21 以上が要ります。

```sh
make setup        # パッケージの取得とコード生成
make setup-node   # Firebase CLI と、スクリプト・ルールのテストの依存パッケージ

make emulators    # ターミナル 1: Firebase のエミュレータを起動する
make seed         # ターミナル 2: 初期データを入れる
make dev          # ターミナル 2: エミュレータに接続して、アプリを Chrome で起動する

make check        # 静的解析とテスト
```

テストの種類は [テスト計画](docs/4-test/test-plan.md)、開発者用のスクリプトと E2E テスト（Flutter では integration test と呼ぶもの）の動かし方は [開発ガイド](docs/development/development.md) にあります。

## ドキュメント

| 文書 | 内容 |
| --- | --- |
| [docs/1-requirements/requirements.md](docs/1-requirements/requirements.md) | 要件定義（今の要件の正本） |
| [docs/2-basic-design/screen-flow.md](docs/2-basic-design/screen-flow.md) | 画面遷移図 |
| [docs/3-detailed-design/architecture.md](docs/3-detailed-design/architecture.md) | 構成図・フォルダの層・クリーンアーキテクチャとの違い・図を直すルール |
| [docs/3-detailed-design/data-model.md](docs/3-detailed-design/data-model.md) | データモデル |
| [docs/3-detailed-design/sequences.md](docs/3-detailed-design/sequences.md) | シーケンス図 |
| [docs/2-basic-design/design-system.md](docs/2-basic-design/design-system.md) | 色・文字・余白・部品・言葉づかいの決まり |
| [docs/development/development.md](docs/development/development.md) | 開発ガイド（手元での動かし方・テスト・スクリプト） |
| [docs/development/development-process.md](docs/development/development-process.md) | 仕様書・作業項目・PR の進め方 |
| [docs/development/operations.md](docs/development/operations.md) | 公開デモの運用（本番の準備と公開・毎日のリセット） |
| [docs/development/tradeoffs.md](docs/development/tradeoffs.md) | 割り切った点と今後の拡張、わざと公開している値 |
| [docs/2-basic-design/client-materials.md](docs/2-basic-design/client-materials.md) | クライアント向けの資料と、画面のデザイン案の更新手順 |
| [docs/development/release-operations.md](docs/development/release-operations.md) | 実際の案件でのリリースと鍵の管理の設計（このプロジェクトでは実施していない） |
| [GLOSSARY.md](GLOSSARY.md) | 用語集 |
| [SECURITY.md](SECURITY.md) | 脆弱性の報告 |

要件と決めた理由は、仕様書の Issue（`spec` のラベル。最初は [Issue #1](https://github.com/appforet/flutter-reservation-app/issues/1)）に残しています。

## ライセンス

[MIT](LICENSE)
