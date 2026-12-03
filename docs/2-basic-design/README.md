# 基本設計書

この文書で分かること: お客様が承認する対象と、承認の記録。承認のあとで画面を変えるときの順番と、このフォルダの文書。

## 1. 承認の記録

受託の開発では、ここにお客様の担当者の承認を記録する。このプロジェクトでは、所有者が依頼者の役も兼ねている。

| 版 | 日付 | 内容 | 承認した人 | 記録の場所 |
| --- | --- | --- | --- | --- |
| 1 | 2026-11-14 | デザイン案の初版（14 画面）。画面の配置と、水色を基調にした色を確定 | リポジトリの所有者 | [#1](https://github.com/appforet/flutter-reservation-app/issues/1) の L23・[#18](https://github.com/appforet/flutter-reservation-app/pull/18) |
| 2 | 2026-11-19 | ホームを足し、メニュー選択・日時選択（週の表）・内容の確認・完了・スタッフのメニューの画面と、下のタブを直した | リポジトリの所有者 | [#33](https://github.com/appforet/flutter-reservation-app/issues/33)・[#35](https://github.com/appforet/flutter-reservation-app/issues/35)・[#39](https://github.com/appforet/flutter-reservation-app/pull/39) |
| 3 | 2026-11-25 | デザイン案を新しいもの（25 枚）に置き換え、配色を森グリーンに決めた | リポジトリの所有者 | [#87](https://github.com/appforet/flutter-reservation-app/issues/87) の L1・L2・[#103](https://github.com/appforet/flutter-reservation-app/pull/103) |
| 4 | 2026-11-26 | ダイアログ・ボトムシート・トーストの 3 枚を足した | リポジトリの所有者 | [#113](https://github.com/appforet/flutter-reservation-app/pull/113) |
| 5 | 2026-11-29 | ホームの今日の空き時間を消し、日時選択に今日の列（2 案のうち案 B）と電話のダイアログを足した | リポジトリの所有者 | [#151](https://github.com/appforet/flutter-reservation-app/pull/151)・[#152](https://github.com/appforet/flutter-reservation-app/pull/152)・[#153](https://github.com/appforet/flutter-reservation-app/pull/153) |

- 日付は、デザイン案を取り込んだ PR をマージした日（日本時間）です。

## 2. 承認の対象

| 対象 | 置き場所 |
| --- | --- |
| 画面一覧と画面遷移図 | [screen-flow.md](screen-flow.md) |
| デザイン案 | [design/](design/)（見方は [client-materials.md](client-materials.md#1-資料の置き場所)） |
| 扱うデータの項目 | [system-overview.md](system-overview.md#3-扱うデータの項目) |
| お客様に見える文言 | デザイン案と画面遷移図の画面の文言 |

承認の対象ではないもの（説明のために載せている）:

- デザインシステム（[design-system.md](design-system.md)）: 作る側が画面をそろえるための、色・文字・余白・部品の決まり。
- 構成図のうち技術的な部分（[system-overview.md](system-overview.md) の構成図と使う外部サービス）。

## 3. 承認のあとで画面を変えるときの順番

1. デザイン案と画面遷移図を直す（手順は [client-materials.md](client-materials.md#3-デザインを更新する手順)）。
2. 承認の記録に 1 行足す。
3. [要件定義書](../1-requirements/requirements.md)と実装を直す。

- 直す順番を表すもので、PR は分けません。要件を変える PR の中で、この順に直します。

## 4. このフォルダの文書

| 文書 | 中身 |
| --- | --- |
| [screen-flow.md](screen-flow.md) | 画面遷移図（生成したもの） |
| [design/](design/) | 画面のデザイン案の元データ |
| [client/](client/) | お客様に渡す HTML の資料（一部は生成したもの） |
| [client-materials.md](client-materials.md) | 資料の置き場所と渡し方、デザイン案を更新する手順 |
| [design-system.md](design-system.md) | 色・文字・余白・部品・言葉づかいの決まり |
| [system-overview.md](system-overview.md) | お客様向けの構成図・使う外部サービス・扱うデータの項目 |

- 資料ごとの置き場所と見方は、[client-materials.md の「1. 資料の置き場所」](client-materials.md#1-資料の置き場所)にあります。
- 文書の全体の地図は [docs/README.md](../README.md) にあります。
