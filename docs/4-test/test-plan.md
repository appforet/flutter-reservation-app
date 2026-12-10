# テスト計画

V 字の段階（単体テスト・結合テスト・総合テスト・受入テスト）と、このプロジェクトのテストの種類の対応と、テストの方針です。コマンドと CI は [development.md](../development/development.md#3-テスト) にあります。

## 1. テストの種類

合格ラインのカバー率は設けていません。README のバッジは、`main` の行のカバー率です（テストで読み込まれた `lib/` のファイルを数え、生成されたファイルも含む）。

| 段階 | 種類 | 対象 | 実行 |
| --- | --- | --- | --- |
| 単体テスト | 単体テスト | 空き枠の計算・予約できる期間・キャンセルの期限・同時 3 件・入力チェック。境界の値を含める | `make test` |
| 単体テスト | ViewModel の単体テスト | 画面ごとの表示する値（読み込み中・失敗・空・成功、時刻の境界）と操作（結果の型、処理中の二度呼び）。画面は作らず、`ProviderContainer` に偽物のリポジトリと固定の時計を入れる | `make test` |
| 単体テスト | ウィジェットテスト | 画面ごとの読み込み中・空・失敗・成功、ボタンの状態、二度押し、枠の競合 | `make test` |
| 結合テスト | ロボットテスト | 画面をまたぐ一連の操作。偽物のリポジトリで動かす | `make test`（`test/robot/`） |
| 結合テスト | セキュリティルールのテスト | 二重予約・他人の予約・役割・期限・項目と大きさの制限 | `make test-rules` |
| 結合テスト | E2E テスト（Flutter では integration test と呼ぶもの） | Chrome とエミュレータで、本物のリポジトリの実装を動かす | `make test-integration` |
| 総合テスト | 総合テスト仕様書（CSV）に沿って、人が確かめる。仕様書の `自動` の列の手順は、E2E テストが PR ごとに確かめるので、人は省いてよい | — | — |
| 受入テスト | 受入テストの項目（お客様が業務の流れで確かめる前提） | — | — |

作業項目の「受け入れ条件」（`## Acceptance criteria（受け入れ条件）`）は、受入テストとは別のもので、作る側が作業の完了を判断する条件です。

## 2. テストの方針

- 画面・ViewModel・サービスは、リポジトリのクラス越しに Firebase を使います。テストでは、`implements` した手書きの偽物に Riverpod の上書きで差し替えます。準備（`test/support/app_harness.dart`）ですべてをまとめて差し替えるので、差し替え忘れで本物の Firebase に触れることはありません。時刻・乱数・環境の設定・ログ・URL を開く処理も、固定の値や記録用のものに差し替えます（[#1](https://github.com/appforet/flutter-reservation-app/issues/1) のテスト方針 1）。
- ViewModel を偽物に差し替える仕組みは作りません。ウィジェットテストも、ViewModel の単体テストも、差し替えるのはリポジトリと時計などだけです（#202 技術的な決定 2）。
- 偽物のリポジトリは Stream で値を流し直せるので、リアルタイムの更新と、確定の時点での競合を再現できます。
- 呼ばれ方そのもの（どのメソッドを何回呼んだか）を確かめたい単体テストでは、`mocktail` を使ってよいことにしています。`pubspec.yaml` には、最初に使う作業項目で足します（[#1](https://github.com/appforet/flutter-reservation-app/issues/1) のテスト方針 2・技術的な決定 32）。
- 層の依存の向き（[architecture.md](../3-detailed-design/architecture.md#フォルダの層)）と、画面と ViewModel の決まり（[architecture.md](../3-detailed-design/architecture.md#画面と-viewmodelmvvm)）は、import を読むテスト（[test/architecture/](../../test/architecture/)。`make test` に含む）で確かめます。ほかの機能の `presentation` から画面の部品以外を使っていないかは、ファイルからは見分けにくいので、レビューで見ます（[#1](https://github.com/appforet/flutter-reservation-app/issues/1) のテスト方針 12）。
- 見た目の画像比較テストと、本物の Firebase に接続するテストは書いていません（手元だけで見た目を比べる補助は `test/support/golden_support.dart`）。

## 3. 総合テストと受入テスト

- 総合テストの手順と仕様書は [system-test/](system-test/README.md)、受入テストの項目は [acceptance-test/](acceptance-test/README.md) にあります。
- 総合テストの最初の実施は 2026-12-06 です（結果は [system-test/results/2026-12-06.csv](system-test/results/2026-12-06.csv)）。
- 最初の実施で × だった項目と、そのあとの直しにかかわる項目のやり直し、そのあとに足した ST-074 の実施は 2026-12-10 です（結果は [system-test/results/2026-12-10.csv](system-test/results/2026-12-10.csv)）。
- 総合テストの項目は、要件定義書の番号と照らします（[文書の地図](../README.md#1-v-字の段階)の図では、総合テストは基本設計書と同じ高さです）。画面から見た動きの決まりを、基本設計書ではなく要件定義書に書いているためです。
- 総合テストには、要件定義書のうち、手元の環境（Web 版とエミュレータ）の画面から確かめられる要件をすべて入れています。入れていない要件と、それを確かめているテストは次のとおりです。

| 要件 | 入れない理由 | 確かめているテスト |
| --- | --- | --- |
| 4.1-6 のうち、公開デモで「登録する」を押せないこと | 公開デモでしか起きない | ウィジェットテスト（[signup_page_test.dart](../../test/features/auth/presentation/signup_page_test.dart) の「公開デモのビルド」） |
| 4.5-3 のうち、スタッフにはプロフィールを作らないことと、作れなかったときの再試行とログアウト | 画面に出ない・手元で作成だけを失敗させる方法がない | ウィジェットテスト（[profile_setup_test.dart](../../test/app/profile_setup_test.dart) の「スタッフでログインしても、プロフィールを作らない」「作れなかったとき」） |
| 4.5-9 公開デモのプロフィール編集の注意書き | 公開デモでしか出ない | ウィジェットテスト（[profile_edit_page_test.dart](../../test/features/profile/presentation/profile_edit_page_test.dart) の「公開デモのビルドの注意書き」） |
| 5 のうち、設定がない・選択肢の外の値のときの既定の値 | 画面から設定を壊せない | 単体テスト（[booking_rules_firestore_test.dart](../../test/features/store_settings/data/booking_rules_firestore_test.dart)） |
| 5 のうち、セキュリティルールでも保証すること | 画面を通らない書き込みを防ぐもの | セキュリティルールのテスト（[tool/firebase/test/rules/](../../tool/firebase/test/rules/)） |
| 6-6 書き込みでログインが無効と分かったとき | 手元で起こす方法がない（`make seed` でアカウントを消しても、ダイアログは出なかった） | ウィジェットテスト（[write_feedback_test.dart](../../test/core/widgets/write_feedback_test.dart) の「認証の失効」） |
| 6-8 のうち、押せる部分が 44×44 以上 | 目では測れない | 単体テスト（[app_theme_test.dart](../../test/core/theme/app_theme_test.dart) の「触れる部分は 44×44 以上」） |
| 7-1 公開デモの公開 | 公開デモの運用 | 確かめていない（CI の `check` は Web 版のビルドまで） |
| 7-2 訪問者の個人情報を持たない、デモ用スタッフは架空のメールアドレス | 公開デモの運用 | デモ用スタッフの値が、スクリプトと同じであることだけ単体テスト（[demo_staff_account_test.dart](../../test/features/auth/domain/demo_staff_account_test.dart)） |
| 7-5 毎日のリセット | 画面から確かめられない | スクリプトのテスト（[reset_demo_data.test.ts](../../tool/firebase/test/scripts/reset_demo_data.test.ts)）。定期実行そのものは確かめていない |
