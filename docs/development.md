# 開発ガイド

手元でアプリを動かし、テストと開発者用のスクリプトを使うための手順です。仕様書・作業項目・PR の進め方は [development-process.md](development-process.md) を、本番の公開と毎日のリセットは [operations.md](operations.md) を見てください。

## 1. 準備

- Flutter は [fvm](https://fvm.app/) で、`.fvmrc` の版（3.47.5）を使います。fvm を通さない `flutter` では動きません。
- エミュレータ・開発者用のスクリプト・ルールのテストには、Node.js 24.12 以上と Java 21 以上が要ります。

```sh
make setup        # パッケージの取得とコード生成（*.g.dart・*.freezed.dart はリポジトリに含めない）
make setup-node   # Firebase CLI と、スクリプト・ルールのテストの依存パッケージ
```

`make` だけを実行すると、コマンドの一覧が出ます。

## 2. アプリを動かす

ターミナルを 2 つ使います。エミュレータ（Auth と Firestore）に接続するので、本物の Firebase には書き込みません。

```sh
make emulators   # ターミナル 1: エミュレータを起動したままにする（終了時にデータを .emulator-data に保存する）
make seed        # ターミナル 2: 初期データ（デモ用スタッフアカウント・メニュー・サンプル予約など）を入れる
make dev         # ターミナル 2: エミュレータに接続して、アプリを Chrome で起動する（make dev DEVICE=<端末の ID> で iOS / Android）
```

エミュレータへの接続は、`--dart-define-from-file=config/dev.json`（`"USE_EMULATOR": true`）で切り替えます。指定なしのビルドは本物の Firebase プロジェクトに接続します。

## 3. テスト

```sh
make check            # コード生成・静的解析（fvm flutter analyze）・テスト（fvm flutter test）をまとめて実行する
make check-firebase   # スクリプトの型の検査と、セキュリティルール・スクリプトのテスト（エミュレータを自動で起動する）
make test-integration # 統合テスト（下の「6. 統合テスト」の準備が要る）
```

統合テストとセキュリティルールのテストは、エミュレータの起動が要るので、`make check` には含めず、別のコマンドで実行します。

### テストの種類

5 種類のテストで確かめています。合格ラインのカバー率は設けていません（README のバッジは、`main` の `flutter test --coverage` の行のカバー率です。テストで読み込まれた `lib/` のファイルを数え、生成されたファイルも含みます）。

| 種類 | 対象 | 実行 |
| --- | --- | --- |
| 単体テスト | 空き枠の計算・予約できる期間・キャンセルの期限・同時 3 件の上限・入力チェック。境界の値（閉店ぎりぎりの枠、30 日後ちょうど、前日 23:59 など）を含める | `make test`（`flutter test`） |
| ウィジェットテスト | 各画面の読み込み中・空・失敗・成功の表示、ボタンの有効・無効、確定の二度押し、枠の競合とエラーの種類ごとの画面の動き | `make test` |
| ロボットテスト | 画面をまたぐ一連の操作（ログイン → 予約 → 一覧 → キャンセル、休業日の追加 → お客さんの画面で選べない など）。偽物のリポジトリで動かす | `make test`（`test/robot/`） |
| セキュリティルールのテスト | 二重予約・他人の予約・役割・キャンセルの期限・項目と大きさの制限など | `make test-rules`（エミュレータが要る） |
| 統合テスト | Chrome でアプリを動かし、エミュレータに本物のリポジトリの実装で接続して、予約が一覧に出ること・同じ時間の 2 件目が拒否されること | `make test-integration`（エミュレータと ChromeDriver が要る） |

### テストの方針

- 画面・コントローラー・サービスは Firebase を直接呼ばず、リポジトリのクラス越しに使います。テストでは、そのクラスを `implements` した手書きの偽物に、Riverpod の上書きで差し替えます。テストの準備（`test/support/app_harness.dart`）で、すべてのリポジトリをまとめて偽物に差し替えるので、差し替え忘れで本物の Firebase に触れることはありません。現在時刻・乱数・環境の設定・ログ出力・URL を開く処理も Riverpod で提供し、テストで固定の値や記録用のものに差し替えます（テスト方針 1）。
- 偽物のリポジトリは Stream で値を流し直せるので、リアルタイムの更新と確定の時点での競合を再現できます。
- 呼ばれ方（どのメソッドを、どの引数で、何回呼んだか、呼ばなかったか）そのものを確かめたい単体テストでは、`mocktail` を使ってよいことにしています。`pubspec.yaml` には、最初に使う作業項目で足します（[Issue #1](https://github.com/appforet/flutter-reservation-app/issues/1) のテスト方針 2・技術的な決定 32）。
- 層の依存の向きの決まり（[architecture.md](architecture.md#動いているときの構成)）は、`lib/` の import を読むテスト（[test/architecture/](../test/architecture/)、`make test` に含む）で確かめます。ほかの機能の `presentation` から画面の部品以外を使っていないかは、ファイルからは見分けにくいので、レビューで見ます（テスト方針 12）。
- 見た目の画像比較テストと、本物の Firebase プロジェクトに接続するテストは書いていません（手元だけで見た目を比べる補助は `test/support/golden_support.dart`）。

### CI

- CI（[.github/workflows/ci.yml](../.github/workflows/ci.yml)）は、プルリクエストと `main` へのプッシュのたびに、コード生成・静的解析・テスト（カバー率の計測）・Web 版のビルド（`check`）、ルールとスクリプトのテスト（`firebase`）、統合テスト（`integration`）を行います。iOS / Android のビルドは含めません。
- `main` へのプッシュでは、`coverage-badge` のジョブがカバー率を計算し、バッジ用のブランチ（`badges`）の `coverage.json` に書きます。外部のサービスやシークレットは使いません。バッジは shields.io がこのファイルを読んで表示します。

## 4. 開発者用のスクリプト

TypeScript のスクリプトとテストを `tool/firebase/` に置いています（Node.js 24.12 以上。手元と CI では、Firebase CLI が対応している 24 系を使います。エミュレータの起動には Java 21 以上が必要です）。
Node.js が `.ts` をそのまま実行するので、JavaScript への変換の手順はありません。型の検査は `make typecheck-node`（`tsc`）で行います。
最初に `make setup-node` で依存パッケージを入れます。Firebase CLI もここで入り、`make emulators` などの Makefile のコマンドはこの CLI を使います（版を `package-lock.json` で固定して、手元と CI でそろえるためです）。

`package-lock.json` が変わったとき（依存パッケージを上げた、別のブランチに切り替えたなど）も、もう一度 `make setup-node` を実行します。入れ直すと `node_modules` がいったん消えるので、エミュレータは止めておきます。

Node.js の依存パッケージを使う Makefile のコマンドは、実行のたびに次のことを確かめます。合わないときは、何もせずにエラーで止まります（自動では入れ直しません）。

- 入れてある依存パッケージが、今の `package-lock.json` のものか。中身で比べるので、ブランチを切り替えて戻っただけなら、そのまま使えます。
- Node.js の版（`tool/firebase/check_node_version.cjs`）。これは、`.ts` を実行するコマンド（`make seed`・`make staff-role`・`make typecheck-node`・`make test-firebase` など）だけが確かめます。`make emulators` など Firebase CLI だけを使うコマンドは、確かめません。

コード生成・静的解析・テスト（`make setup`・`make check`）には、Node.js は要りません。エミュレータ（`make emulators`）は Firebase CLI を使うので、`make setup-node` が要ります（別に入れた CLI を使うときは `make emulators FIREBASE=firebase`）。

### 初期データの投入・リセット

```sh
make emulators   # 別のターミナルで起動しておく
make seed        # エミュレータを初期状態に戻す
```

デモを初期状態に戻します。公開デモの毎日のリセット（[operations.md](operations.md#5-毎日のリセット)）も、同じスクリプトを本番に向けて実行しています。何度実行しても同じ状態になります（実行中に訪問者の書き込みが重なった場合を除きます。下の説明を参照）。

- デモ用スタッフアカウントを削除して、同じ UID・初期値で作り直します。メールアドレス・パスワード・表示名のほか、写真の URL や追加されたログイン方法なども残りません。そのあと、ほかのアカウントをすべて削除します。
  - デモ用スタッフアカウントを先に作り直すので、ほかのアカウントの削除が途中で失敗しても、スタッフはログインできます。
  - 作り直しの途中で失敗したときは、少し待ってやり直します（3 回まで）。3 回とも失敗したときだけは、デモ用スタッフアカウントがない状態でエラーで終わることがあります。もう一度実行してください。
  - 作り直すので、リセットの時点でログイン中だったデモ用スタッフも、匿名のお客さんと同じく、次のトークンの更新（最大 1 時間以内）でようこそ（ログインしていない人の最初の画面）に戻ります。
- 店舗の下のデータを初期状態に戻して、翌日以降の営業する 3 日ぶんのサンプル予約 4 件を入れ直します。
  - 初期データが持つドキュメント（店舗・スタッフの役割・営業時間・初期のメニューと担当者）は、消さずに初期値で上書きします。リセットの間も、スタッフの役割と設定がなくなる時間はありません。
  - それ以外（予約・占有の記録・休業日・追加されたメニューや担当者・ほかのメンバー・お客さんのプロフィールと次の会員番号）は、すべて消します。会員番号は 000001 からやり直します。
  - 削除は、消すものが残っていないことを確かめられるまで繰り返します。削除の途中で訪問者が書いて、予約と占有の記録の片方だけが残ることを防ぐためです。
  - サンプル予約が訪問者の予約と同じ時間でぶつかった場合は、少し待って削除からやり直します（3 回まで）。
    3 回ともぶつかるとエラーで終わりますが、店舗の設定とスタッフの役割は初期値に戻っているので、デモは使えます。もう一度実行してください。
  - 消すものがないことを確かめたあとに書かれて、サンプル予約とぶつからなかった訪問者の予約は、次のリセットまで残ることがあります（予約と占有の記録はそろっています）。

デモ用スタッフアカウントの値（公開前提）は `tool/firebase/demo_staff_account.json` にあります。アプリに埋め込む値もこれと同じにします（[tradeoffs.md](tradeoffs.md#デモ用スタッフアカウントの値)）。

### スタッフの役割の付与・解除

指定したアカウントのメンバーのドキュメント（`stores/demo-store/members/{uid}`）を作る・消すスクリプトです。

```sh
make staff-role ARGS="grant --email someone@example.com"   # 付与（--uid <uid> でも指定できる）
make staff-role ARGS="revoke --email someone@example.com"  # 解除
```

スクリプトは `make` から実行します（直接実行すると、Node.js の版と依存パッケージの確認を通りません）。本番に向けて実行するときは、[operations.md](operations.md#3-スクリプトを本番に向けて実行する) を見てください。

## 5. ルールとスクリプトのテスト

```sh
make typecheck-node  # 型の検査
make test-rules      # セキュリティルールのテスト
make test-firebase   # セキュリティルールと、開発者用のスクリプトのテスト
make check-firebase  # 型の検査と上のテストをまとめて実行する（CI の firebase ジョブと同じ）
```

- エミュレータをテスト用に起動して実行し、終わると止めます。テスト用の設定（`firebase.test.json`）でポートを開発用と分けてあるので、`make emulators` を起動したままでも実行できます。テストどうしはポートが同じなので、2 つを同時には実行できません（別の worktree でも同じです）。
- テスト用のプロジェクト（`demo-reservation-app`）を使うので、開発用のエミュレータに保存したデータは消えません。
- 30 分の単位は、Dart では `lib/features/reservation/domain/slot_minutes.dart`、セキュリティルールでは `firestore.rules` の `slotMinutes()`、Node.js では `tool/firebase/src/constants.ts` の `SLOT_MINUTES` の 1 か所ずつにまとめています。

## 6. 統合テスト（Web とエミュレータ）

`integration_test/reservation_test.dart` は、Web（Chrome）でアプリを起動し、Firebase のエミュレータ（Auth と Firestore）に、偽物ではない本物のリポジトリの実装で接続して確かめるテストです。次の 2 点を確かめます。

- 匿名ログインしたお客さんが、ホーム → 下のタブの「予約する」→ メニュー選択 → 表の ◎ →「確認画面へ」→ 内容の確認 → 確定 →「ホームに戻る」→ 下のタブの「マイページ」と進むと、その予約がマイページの「ご予約中」に出て、予約詳細で「予約確定」と表示される。
- サンプル予約と同じ時間に、本物のリポジトリの実装から直接予約を作ろうとすると、枠の競合のエラーになる。

Web では `flutter test integration_test` を使えないので、ChromeDriver を起動したうえで `flutter drive` で実行します。iOS / Android では実行しません。本物の Firebase プロジェクトには接続しません（`--dart-define-from-file=config/dev.json` を付けずに実行すると、接続する前に失敗します）。
`make test` には含まれません。CI では、プルリクエストごとに `integration` ジョブで実行します。

### 準備（初回だけ）

- `make setup` と `make setup-node`（上の「1. 準備」）。
- 手元の Chrome と同じ版の ChromeDriver を入れます。次のコマンドで、Chrome for Testing の配布物を、リポジトリの外（`~/.cache/chromedriver`）に取得できます（版は Chrome の「設定 → Chrome について」で確かめます）。
  リポジトリの中で `--path` を付けずに実行すると、今のフォルダに `chromedriver/` ができるので、付けて実行します。

  ```sh
  npx @puppeteer/browsers install chromedriver@<Chrome の版> --path ~/.cache/chromedriver   # 例: chromedriver@157.0.8103.79
  ```

  PATH は通らないので、最後に表示されるパス（例: `~/.cache/chromedriver/chromedriver/mac_arm-157.0.8103.79/chromedriver-mac-arm64/chromedriver`）で起動します。下の手順の `<ChromeDriver のパス>` は、このパスです。
  Chrome が更新されて版が変わったら、新しい版で入れ直します。

### 実行する（まとめて）

ターミナルを 2 つ使います。開発用のエミュレータ（`make emulators`）とポートが同じなので、止めておきます。

```sh
# ターミナル 1: ChromeDriver を起動したままにする
<ChromeDriver のパス> --port=4444

# ターミナル 2: エミュレータを使い捨てで起動し、初期データを入れてから統合テストを実行する（終わるとエミュレータも止まる）
make test-integration
```

`make test-integration` は、保存してある開発用のエミュレータのデータ（`.emulator-data`）を読み書きしません。

### 実行する（1 つずつ）

うまく動かないときに、手順を分けて確かめる方法です。`make emulators` で起動すると、`make seed` が開発用のエミュレータのデータを初期状態に戻す（アカウントと予約が消える）ことに注意してください。

```sh
make emulators              # ターミナル 1: エミュレータ（Auth と Firestore）を起動する
<ChromeDriver のパス> --port=4444    # ターミナル 2: ChromeDriver を起動する

# ターミナル 3:
make seed                   # 初期データ（サンプル予約を含む）を入れる
fvm flutter drive --driver=test_driver/integration_test.dart --target=integration_test/reservation_test.dart -d web-server --dart-define-from-file=config/dev.json
```

- サンプル予約の日時は、`make seed` が「翌日以降の営業する日」に入れます。テストはエミュレータの占有の記録を読んで、その時間を特定します。
- テストは実行のたびに、新しい匿名のお客さんで予約を 1 件作ります（画面から、最初の週の表の 2 日目以降の最初の ◎ に）。`make seed` をやり直さなくても続けて実行できますが、予約は溜まっていき、空いている時間（◎）が最初の週になくなると失敗します。そのときは `make seed` で初期データを入れ直します。

## 7. README のスクリーンショット

README の画像（`docs/screenshots/`）は、テストの偽物のリポジトリでアプリを起動して撮っています。シミュレータ・エミュレータ・ネットは使いません。

```sh
make screenshots   # docs/screenshots/ の PNG を撮り直す
```

- 撮る画面とデータは [tool/screenshots/readme_screenshots_test.dart](../tool/screenshots/readme_screenshots_test.dart) に書いています。スマホの画面（390×844）を 2 倍の解像度で撮り、日時は 2026-11-12（木）9:00 に固定しています。
- 文字の描かれ方が OS で違うので、Mac で撮ります。画面の確かめではないので、`make test` と CI には入れていません。
- 画面の見た目を変えたら撮り直し、README の画像の説明（`alt`）も合わせて直します。
