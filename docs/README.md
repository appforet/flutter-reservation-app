# 文書の地図

この文書で分かること: V 字の段階ごとの文書の置き場所と、読む人ごとの入口。

## 1. V 字の段階

```mermaid
flowchart TB
    R["1. 要件定義書"] --> B["2. 基本設計書"] --> D["3. 詳細設計書"] ---> C["実装"]
    A["受入テスト"] ~~~ S["総合テスト"] ~~~ J["結合テスト"] ~~~ U["単体テスト"]
    U --> J --> S --> A
    U --- C
```

- 左の文書を上から順に書き、実装したあと、右のテストを下から順に行います。
- 段階とテストの種類（ウィジェットテスト・E2E テストなど）の対応と、テストの方針は [test-plan.md](4-test/test-plan.md) にあります。
- 段階の名前は [GLOSSARY.md](../GLOSSARY.md#開発の文書とテスト) に合わせています。

## 2. 段階ごとの文書

フォルダは、段階の番号の順に並べています。

| 段階 | フォルダ | 文書 |
| --- | --- | --- |
| 要件定義書 | [1-requirements/](1-requirements/) | [requirements.md](1-requirements/requirements.md)（今の要件の正本）・[initial-request.md](1-requirements/initial-request.md)（最初の依頼） |
| 基本設計書 | [2-basic-design/](2-basic-design/) | [README.md](2-basic-design/README.md)（このフォルダの目次・承認の対象と記録）から、画面遷移図・デザイン案・[system-overview.md](2-basic-design/system-overview.md)（お客様向けの構成図・扱うデータの項目）などをたどる |
| 詳細設計書 | [3-detailed-design/](3-detailed-design/) | [architecture.md](3-detailed-design/architecture.md)（全体の構成・画面と ViewModel・クリーンアーキテクチャとの違い・図を直すルール）・[data-model.md](3-detailed-design/data-model.md)（データモデル）・[sequences.md](3-detailed-design/sequences.md)（シーケンス図） |
| テスト | [4-test/](4-test/) | [test-plan.md](4-test/test-plan.md)（テスト計画）・[system-test/](4-test/system-test/README.md)（総合テストの手順と仕様書）・[acceptance-test/](4-test/acceptance-test/README.md)（受入テストの項目） |
| 開発と運用（V 字の外） | [development/](development/) | [development.md](development/development.md)（手元での動かし方・テスト・スクリプト）・[development-process.md](development/development-process.md)（仕様書・作業項目・PR の進め方）・[operations.md](development/operations.md)（公開デモの運用）・[release-operations.md](development/release-operations.md)（実際の案件でのリリースと鍵の管理）・[tradeoffs.md](development/tradeoffs.md)（割り切った点と今後の拡張） |

- 言葉の定義は [GLOSSARY.md](../GLOSSARY.md) にあります。

## 3. 読む人ごとの入口

| 読む人 | 最初に読む文書 | 続けて読む文書 |
| --- | --- | --- |
| お客様（発注する人） | [2-basic-design/README.md](2-basic-design/README.md) | 承認の対象の文書（画面遷移図・デザイン案・扱うデータの項目）・[受入テストの項目](4-test/acceptance-test/README.md) |
| 面接官・引き継ぎ先 | ルートの [README.md](../README.md) | この地図 → [requirements.md](1-requirements/requirements.md) → [architecture.md](3-detailed-design/architecture.md) |
| プログラマー | [architecture.md](3-detailed-design/architecture.md) | [data-model.md](3-detailed-design/data-model.md)・[sequences.md](3-detailed-design/sequences.md)・[development.md](development/development.md) |
| テストをする人 | [test-plan.md](4-test/test-plan.md) | [総合テストの手順](4-test/system-test/README.md)・[requirements.md](1-requirements/requirements.md) |

## 4. 知りたいことごとの案内

| 知りたいこと | 読む資料 |
| --- | --- |
| 画面と使い方 | [screen-flow.md](2-basic-design/screen-flow.md)（画面遷移図） |
| 今の要件 | [requirements.md](1-requirements/requirements.md) |
| 決めた理由 | 仕様書の Issue（`spec` のラベル。最初は [#1](https://github.com/appforet/flutter-reservation-app/issues/1)） |
| 手元での開発・テスト | [development.md](development/development.md) |
| 公開とリセットの運用 | [operations.md](development/operations.md)・[tradeoffs.md](development/tradeoffs.md) |
