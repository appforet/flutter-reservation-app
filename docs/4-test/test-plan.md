# テスト計画

V 字の段階（単体テスト・結合テスト・総合テスト・受入テスト）と、このプロジェクトのテストの種類の対応と、テストの方針です。コマンドと CI は [development.md](../development/development.md#3-テスト) にあります。

## 1. テストの種類

合格ラインのカバー率は設けていません。README のバッジは、`main` の行のカバー率です（テストで読み込まれた `lib/` のファイルを数え、生成されたファイルも含む）。

| 段階 | 種類 | 対象 | 実行 |
| --- | --- | --- | --- |
| 単体テスト | 単体テスト | 空き枠の計算・予約できる期間・キャンセルの期限・同時 3 件・入力チェック。境界の値を含める | `make test` |
| 単体テスト | ウィジェットテスト | 画面ごとの読み込み中・空・失敗・成功、ボタンの状態、二度押し、枠の競合 | `make test` |
| 結合テスト | ロボットテスト | 画面をまたぐ一連の操作。偽物のリポジトリで動かす | `make test`（`test/robot/`） |
| 結合テスト | セキュリティルールのテスト | 二重予約・他人の予約・役割・期限・項目と大きさの制限 | `make test-rules` |
| 結合テスト | E2E テスト（Flutter では integration test と呼ぶもの） | Chrome とエミュレータで、本物のリポジトリの実装を動かす | `make test-integration` |
| 総合テスト | 総合テスト仕様書（CSV）に沿って、人が確かめる | — | — |
| 受入テスト | 受入テストの項目（お客様が業務の流れで確かめる前提） | — | — |

作業項目の「受け入れ条件」（`## Acceptance criteria（受け入れ条件）`）は、受入テストとは別のもので、作る側が作業の完了を判断する条件です。

## 2. テストの方針

- 画面・コントローラー・サービスは、リポジトリのクラス越しに Firebase を使います。テストでは、`implements` した手書きの偽物に Riverpod の上書きで差し替えます。準備（`test/support/app_harness.dart`）ですべてをまとめて差し替えるので、差し替え忘れで本物の Firebase に触れることはありません。時刻・乱数・環境の設定・ログ・URL を開く処理も、固定の値や記録用のものに差し替えます（[#1](https://github.com/appforet/flutter-reservation-app/issues/1) のテスト方針 1）。
- 偽物のリポジトリは Stream で値を流し直せるので、リアルタイムの更新と、確定の時点での競合を再現できます。
- 呼ばれ方そのもの（どのメソッドを何回呼んだか）を確かめたい単体テストでは、`mocktail` を使ってよいことにしています。`pubspec.yaml` には、最初に使う作業項目で足します（[#1](https://github.com/appforet/flutter-reservation-app/issues/1) のテスト方針 2・技術的な決定 32）。
- 層の依存の向き（[architecture.md](../3-detailed-design/architecture.md#フォルダの層)）は、import を読むテスト（[test/architecture/](../../test/architecture/)。`make test` に含む）で確かめます。ほかの機能の `presentation` から画面の部品以外を使っていないかは、ファイルからは見分けにくいので、レビューで見ます（[#1](https://github.com/appforet/flutter-reservation-app/issues/1) のテスト方針 12）。
- 見た目の画像比較テストと、本物の Firebase に接続するテストは書いていません（手元だけで見た目を比べる補助は `test/support/golden_support.dart`）。
