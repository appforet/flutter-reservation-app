# 開発ガイド

手元でアプリを動かし、テストと開発者用のスクリプトを使う手順です。仕様書・作業項目・PR の進め方は [development-process.md](development-process.md)、本番の公開と毎日のリセットは [operations.md](operations.md) にあります。

## 1. 準備

- Flutter は [fvm](https://fvm.app/) で `.fvmrc` の版（3.47.5）を使います。fvm を通さない `flutter` では動きません。
- エミュレータ・開発者用のスクリプト・ルールのテストには、Node.js 24.12 以上と Java 21 以上が要ります。

```sh
make setup        # パッケージの取得とコード生成（*.g.dart・*.freezed.dart はリポジトリに含めない）
make setup-node   # Firebase CLI と、スクリプト・ルールのテストの依存パッケージ
make              # コマンドの一覧
```

## 2. アプリを動かす

エミュレータ（Auth と Firestore）に接続するので、本物の Firebase には書き込みません。

```sh
make emulators   # ターミナル 1: 起動したままにする（終了時に .emulator-data に保存する）
make seed        # ターミナル 2: 初期データを入れる
make dev         # ターミナル 2: アプリを Chrome で起動する（make dev DEVICE=<端末の ID> で iOS / Android）
```

エミュレータへの接続は `--dart-define-from-file=config/dev.json`（`"USE_EMULATOR": true`）で切り替えます。指定しないビルドは、本物の Firebase に接続します。

## 3. テスト

テストの種類と方針は [test-plan.md](../4-test/test-plan.md) にあります。

```sh
make check            # コード生成・静的解析・テスト
make check-firebase   # スクリプトの型の検査と、ルール・スクリプトのテスト（エミュレータを自動で起動する）
make test-integration # E2E テスト（Flutter では integration test と呼ぶもの。6. の準備が要る）
```

ルールのテストと E2E テストは、エミュレータが要るので `make check` には入れていません。

### CI

- [ci.yml](../../.github/workflows/ci.yml) は、PR と `main` へのプッシュのたびに次を行います。iOS / Android のビルドは含めません。
  - `check`: コード生成・静的解析・テスト（カバー率）・Web 版のビルド
  - `firebase`: ルールとスクリプトのテスト
  - `integration`: E2E テスト
- `main` へのプッシュでは、`coverage-badge` がカバー率をバッジ用のブランチ（`badges`）の `coverage.json` に書きます。外部のサービスやシークレットは使わず、shields.io がこのファイルを読んで表示します。

## 4. 開発者用のスクリプト

TypeScript のスクリプトとテストを `tool/firebase/` に置いています。Node.js が `.ts` をそのまま実行するので、変換の手順はありません（型の検査は `make typecheck-node`）。手元と CI では、Firebase CLI が対応している 24 系を使います。

- Firebase CLI も `make setup-node` で入り、Makefile はこの CLI を使います。版を `package-lock.json` で固定し、手元と CI でそろえるためです（別の CLI を使うときは `make emulators FIREBASE=firebase`）。
- `package-lock.json` が変わったら（依存を上げた・ブランチを切り替えたなど）、`make setup-node` をやり直します。`node_modules` がいったん消えるので、エミュレータは止めておきます。
- Node.js を使う Makefile のコマンドは、実行のたびに次を確かめ、合わなければ何もせずに止まります（自動では入れ直しません）。
  - 入れてある依存が、今の `package-lock.json` のものか（中身で比べるので、ブランチを切り替えて戻っただけならそのまま使える）
  - Node.js の版。`.ts` を実行するコマンド（`make seed`・`make staff-role` など）だけが確かめ、Firebase CLI だけを使うコマンド（`make emulators` など）は確かめない
- `package.json` の `overrides` の `tar` は、間接の依存の脆弱性を直すために、firebase-tools と node-gyp が指定している 7 系から 8 系に上げたものです（#186）。
  - tar 8 では、node-gyp がヘッダーを展開できません。node-gyp を呼ぶのは、re2 のインストールの処理で、作り済みのファイルをダウンロードできなかったときだけです。そのときも re2 は superstatic の任意の依存なので `npm ci` は止まらず、superstatic は re2 なしで動きます。re2 の作り済みのファイルがない環境（新しい Node.js の版など）で使うときは、この上書きを見直します。
  - firebase-tools を上げるときは、tar の指定が 8 系を含むようになっていれば、上書きを外します。
  - `glob` の下の `minimatch` は上書きしません。11 系にすると glob 10 がワイルドカードで何も返さなくなり、Hosting のデプロイで公開するファイルが 0 件になります。minimatch の警告（`escape()` の不具合）は、glob も firebase-tools も `escape()` を呼んでいないので、却下しています。
- コード生成・静的解析・テスト（`make setup`・`make check`）には、Node.js は要りません。

### 初期データの投入・リセット

```sh
make seed   # エミュレータを初期状態に戻す（先に make emulators を起動しておく）
```

公開デモの毎日のリセット（[operations.md](operations.md#5-毎日のリセット)）も、同じスクリプトを本番に向けて実行しています。何度実行しても同じ状態になります（実行中に訪問者の書き込みが重なったときを除く）。

- **アカウント**: デモ用スタッフアカウントを、同じ UID・初期値で作り直してから（メールアドレス・パスワード・表示名を初期値に戻し、写真の URL や追加されたログイン方法なども残らない）、ほかのアカウントをすべて消します。
  - スタッフを先に作り直すので、あとの削除が途中で失敗しても、スタッフはログインできます。
  - 作り直しが 3 回続けて失敗したときだけは、スタッフがない状態でエラーで終わることがあります。もう一度実行してください。
  - リセットの時点でログイン中だったスタッフも、お客さんと同じく、次のトークンの更新（最大 1 時間）でようこそに戻ります。
- **店舗のデータ**: 初期データにあるもの（店舗・スタッフの役割・営業時間・初期のメニューと担当者）は、消さずに上書きします。リセットの間も、役割と設定がなくなる時間はありません。それ以外（予約・占有の記録・休業日・追加されたメニューや担当者・ほかのメンバー・プロフィールと次の会員番号）は消し、会員番号は 000001 からやり直します。`make staff-role` で役割を付けた人も、次のリセットで消えます。
  - 削除は、消すものが残っていないと確かめられるまで繰り返します。途中で訪問者が書いて、予約と占有の記録の片方だけが残るのを防ぐためです。
- **サンプル予約**: 翌日以降の営業する 3 日に 4 件入れます。訪問者の予約とぶつかったら、少し待って削除からやり直します（3 回まで）。3 回ともぶつかったらエラーで終わりますが、設定と役割は戻っているので、デモは使えます。もう一度実行してください。
  - 消すものがないことを確かめたあとに書かれて、ぶつからなかった訪問者の予約は、次のリセットまで残ることがあります（予約と占有の記録はそろっています）。

デモ用スタッフアカウントの値（公開前提）は `tool/firebase/demo_staff_account.json` にあり、アプリに埋め込む値も同じにします（[tradeoffs.md](tradeoffs.md#デモ用スタッフアカウントの値)）。

### スタッフの役割の付与・解除

メンバーのドキュメント（`stores/demo-store/members/{uid}`）を作る・消すスクリプトです。

```sh
make staff-role ARGS="grant --email someone@example.com"   # 付与（--uid <uid> でもよい）
make staff-role ARGS="revoke --email someone@example.com"  # 解除
```

`make` から実行します（直接実行すると、Node.js の版と依存の確認を通りません）。本番に向けては [operations.md](operations.md#3-スクリプトを本番に向けて実行する) を見てください。

## 5. ルールとスクリプトのテスト

```sh
make typecheck-node  # 型の検査
make test-rules      # セキュリティルールのテスト
make test-firebase   # ルールとスクリプトのテスト
make check-firebase  # 上の全部（CI の firebase と同じ）
```

- テスト用のエミュレータを起動して実行し、終わると止めます。ポートを開発用と分けてある（`firebase.test.json`）ので、`make emulators` を起動したままでも実行できます。ただし、テストどうしは同じポートなので、2 つ同時には実行できません（別の worktree でも同じ）。
- テスト用のプロジェクト（`demo-reservation-app`）を使うので、開発用のデータは消えません。
- 30 分の単位は、Dart（`slot_minutes.dart`）・ルール（`slotMinutes()`）・Node.js（`constants.ts` の `SLOT_MINUTES`）の 1 か所ずつにまとめています。

## 6. E2E テスト（Web とエミュレータ）

[integration_test/](../../integration_test/) のテストは、Chrome でアプリを起動し、エミュレータに本物のリポジトリの実装で接続して、次のことを確かめます。

- [reservation_test.dart](../../integration_test/reservation_test.dart)
  - 匿名のお客さんが予約の流れを最後まで進むと、マイページの「ご予約中」に出て、予約詳細で「予約確定」と出る。
  - サンプル予約と同じ時間に直接予約を作ろうとすると、枠の競合のエラーになる。
- [browser_back_test.dart](../../integration_test/browser_back_test.dart)
  - 完了のあとにブラウザの「戻る」を押し続けると、内容の確認・日時選択は出ずに、ホームに戻れる（本物の履歴を `history.back()` で戻す。ホームのメニューのカード・「予約する」タブ・枠の競合のあと）。
  - ログアウトのあとにブラウザの「戻る」を押し続けると、お客さんの画面とログイン画面は出ずに、ログインの前に開いたお店に戻れる。
- [schedule_save_test.dart](../../integration_test/schedule_save_test.dart)
  - スタッフが営業時間・予約枠で、営業時間・予約の決まり・休業日を変えて「保存する」を押すと、1 回のトランザクションの書き込みがルールに拒まれず（ログアウトにならず）、3 つとも保存される。初期の値に戻して保存し直す。
- [fonts_test.dart](../../integration_test/fonts_test.dart)
  - ようこそとログインの画面のフォントを、アプリと同じ場所からだけ読む（総合テスト ST-067 の手順 3。ブラウザが読んだファイルの記録を見る）。

テストのファイルごとに、新しいページでアプリを起動します（`make test-integration` が、`integration_test/` の `*_test.dart` を、名前の順にすべて実行する）。`Makefile` の `INTEGRATION_PROFILE_TESTS` のファイルは、プロファイルのビルドで動かします（理由は各ファイルの先頭）。1 つだけ動かすときは `make test-integration INTEGRATION_TESTS=integration_test/browser_back_test.dart`。

Web では `flutter test integration_test` を使えないので、ChromeDriver を起動して `flutter drive` で実行します。iOS / Android では実行しません。`config/dev.json` を付けずに実行すると、接続の前に失敗します（本番には接続しません）。CI では PR ごとに `integration` で実行します。

### 準備（初回だけ）

- `make setup` と `make setup-node`。
- 手元の Chrome と同じ版の ChromeDriver を、リポジトリの外に入れます（版は Chrome の「設定 → Chrome について」で確かめる）。`--path` を付けないと、今のフォルダに `chromedriver/` ができます。

  ```sh
  npx @puppeteer/browsers install chromedriver@<Chrome の版> --path ~/.cache/chromedriver   # 例: chromedriver@157.0.8103.79
  ```

  PATH は通らないので、最後に出るパス（例: `~/.cache/chromedriver/chromedriver/mac_arm-157.0.8103.79/chromedriver-mac-arm64/chromedriver`）で起動します。下の `<ChromeDriver のパス>` はこれです。Chrome の版が変わったら入れ直します。

### 実行する

開発用のエミュレータとポートが同じなので、`make emulators` は止めておきます。

```sh
<ChromeDriver のパス> --port=4444   # ターミナル 1: 起動したままにする
make test-integration               # ターミナル 2: エミュレータを使い捨てで起動し、初期データを入れて実行する
```

`make test-integration` は、開発用のデータ（`.emulator-data`）を読み書きしません。

Chrome は、窓を出さずに起動します。動いている様子を見たいときは、`make test-integration HEADLESS=no` で窓を出します。

うまく動かないときは、手順を分けて確かめます。この方法では `make seed` が開発用のデータを初期状態に戻す（アカウントと予約が消える）ので注意してください。

```sh
make emulators                      # ターミナル 1
<ChromeDriver のパス> --port=4444   # ターミナル 2
make seed                           # ターミナル 3
fvm flutter drive --driver=test_driver/integration_test.dart --target=integration_test/reservation_test.dart -d web-server --dart-define-from-file=config/dev.json
```

- テストは、エミュレータの占有の記録を読んでサンプル予約の時間を特定します。
- 実行のたびに、新しい匿名のお客さんで予約を作ります（`reservation_test.dart` は 1 件、`browser_back_test.dart` は 4 件。どれも最初の週の 2 日目以降の最初の ◎）。続けて実行できますが、最初の週の ◎ がなくなると失敗するので、そのときは `make seed` をやり直します。

## 7. README のスクリーンショット

README の画像（`docs/screenshots/`）は、テストの偽物のリポジトリでアプリを起動して撮ります。シミュレータ・エミュレータ・ネットは使いません。

```sh
make screenshots   # docs/screenshots/ を撮り直す
```

- 撮る画面とデータは [tool/screenshots/readme_screenshots_test.dart](../../tool/screenshots/readme_screenshots_test.dart) にあります。390×844 を 2 倍の解像度で撮り、日時は 2026-11-12（木）9:00 に固定しています。
- 文字の描かれ方が OS で違うので、Mac で撮ります。画面の確かめではないので、`make test` と CI には入れていません。
- 見た目を変えたら撮り直し、README の画像の説明（`alt`）も合わせて直します。
