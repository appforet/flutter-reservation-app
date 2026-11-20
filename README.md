# reservation_app

A new Flutter project.

## クライアント向けの資料

仕様の説明資料・画面遷移図・画面のデザイン案は、このリポジトリを正本として管理し、Firebase Hosting で公開します。
Claude の Artifact は作業用で、アカウントに属するため、担当者が替わると URL が変わります。お客さまに渡す URL は Hosting のものにしてください。

| 資料 | 元データ | 公開される場所 |
| --- | --- | --- |
| 入口のページ | `web/client/index.html` | `/client/` |
| 仕様の説明資料 | `web/client/reservation-overview.html` | `/client/reservation-overview.html` |
| 画面遷移図 | `docs/design/` と `tool/design_preview/build.mjs` の画面のつながりの定義（生成元） | `/client/screen-flow.html` |
| 画面のデザイン案（一覧） | `docs/design/`（生成元） | `/client/design/` |
| 画面のデザイン案（1 画面ずつ） | `docs/design/*.dc.html`（生成元） | `/client/design/screens/<画面名>.html` |

`web/` の中身は `flutter build web` で `build/web` にコピーされ、アプリと一緒に Hosting へ公開されます。

### 画面のデザイン案

- `docs/design/` は、Claude の Artifact の Design 形式の元データです。
  - `canvas.json`: 画面の並び順・グループ・メモ
  - `*.dc.html`: 1 ファイル 1 画面
- `*.dc.html` は Design 専用の書き方（`{{ }}`・`<sc-for>`・`<sc-if>`）を含むため、そのままではブラウザで正しく表示できません。
  次のスクリプトで、誰でも見られる静的な HTML を `web/client/design/` に、画面遷移図を `web/client/screen-flow.html` に生成します（Node.js 18 以上、依存パッケージなし）。

  ```sh
  node tool/design_preview/build.mjs          # 生成する
  node tool/design_preview/build.mjs --check  # 生成結果が元データと一致しているか確かめる（make check-design と同じ。CI でも実行する）
  ```

  一覧ページと画面遷移図のレイアウトはスクリプトで決まるので、生成し直しても形は変わりません。`web/client/design/` と `web/client/screen-flow.html` は直接編集しないでください。
- 画面遷移図に載せる画面・つながり・矢印の言葉は、`tool/design_preview/build.mjs` の `SCREEN_FLOW` に書きます（`canvas.json` は Artifact から書き戻すと上書きされるため、そこには書きません）。
  デザイン案に画面を足したり名前を変えたりしたときは、`SCREEN_FLOW` の載せる画面か載せない画面のどちらかに入れます。どちらにもない画面があると、生成と `--check` が失敗します。
- 仕様の説明資料の画面の例は、`web/client/design/screens/` の画面をそのまま埋め込んでいます。デザインを直して生成し直すと、説明資料の画面も変わります。

### デザインを更新する手順

1. `docs/design/` の元データを Design の Artifact に読み込みます。
   Artifact が手元にない場合は、Claude に「`docs/design/` から Design の Artifact を作って」と頼むと、同じ内容の Artifact を作り直せます。
2. Artifact で画面を直します。
3. 直した `canvas.json` と `*.dc.html` を `docs/design/` に書き戻します。
4. `node tool/design_preview/build.mjs` を実行して、生成結果も一緒にコミットします。
5. Hosting にデプロイすると、お客さまに渡した URL の内容が新しくなります。

## 下部タブの見た目（端末ごとの違い）

お客さん・スタッフの下部タブは、画面の下に浮いたガラス風のタブバーです（`lib/core/widgets/app_glass_tab_bar.dart` の `AppGlassTabBar`、#36）。

| 端末 | 表現 |
| --- | --- |
| iOS | すりガラスのぼかし・半透明・縁の光。背景の歪み（レンズの屈折）はない |
| Android | iOS と同じ（歪みはない） |
| Web | iOS と同じ（歪みはない） |

- どの端末でも同じ軽い表現です。iOS・Android の背景の歪みは出していません。試作で、歪みを出せる `liquid_glass_widgets` を試しましたが、タブバーの外で離したら元のタブに戻る動きがなく、指を素早く払うと隣のタブへ送る動きがあって「離した位置のタブに移る」と食い違うため、使わないことにしました（#36 の PR に試作の結果を書いています）。パッケージを使わない場合は、iOS・Android の歪みは求めない、という #36 の決まりに従っています。
- 板の不透明度は 78% で、デザイン案（64%）より少し濃くしています。後ろの画面が真っ黒でも、タブの文字・アイコンとのコントラスト比を 4.5 以上に保つためです（64% では、選んでいないタブが 4.0 になります）。この確認は `test/core/widgets/app_glass_tab_bar_test.dart` にあります。
- 画面の中身は、タブバーの後ろまで広がります（後ろの画面が透けて見えます）。タブバーに隠れるぶんは、外枠（`AppTabScaffold`）が `MediaQuery` の下の余白として中の画面に渡します。画面を作るときは、`ListView` などの `padding` を指定するなら、下の余白に `MediaQuery.paddingOf(context).bottom` を足してください（詳しくは `lib/core/widgets/app_tab_scaffold.dart` のコメント）。

## 開発者用のスクリプトとセキュリティルールのテスト

TypeScript のスクリプトとテストを `tool/firebase/` に置いています（Node.js 24.12 以上。手元と CI では、Firebase CLI が対応している 24 系を使います。エミュレータの起動には Java 21 以上が必要です）。
Node.js が `.ts` をそのまま実行するので、JavaScript への変換の手順はありません。型の検査は `make typecheck-node`（`tsc`）で行います。
最初に依存パッケージを入れます。Firebase CLI もここで入り、`make emulators` などの Makefile のコマンドはこの CLI を使います（版を `package-lock.json` で固定して、手元と CI でそろえるためです）。

```sh
make setup-node
```

`package-lock.json` が変わったとき（依存パッケージを上げた、別のブランチに切り替えたなど）も、もう一度これを実行します。入れ直すと `node_modules` がいったん消えるので、エミュレータは止めておきます。

Node.js の依存パッケージを使う Makefile のコマンドは、実行のたびに次のことを確かめます。合わないときは、何もせずにエラーで止まります（自動では入れ直しません）。

- 入れてある依存パッケージが、今の `package-lock.json` のものか。中身で比べるので、ブランチを切り替えて戻っただけなら、そのまま使えます。
- Node.js の版（`tool/firebase/check_node_version.cjs`）。これは、`.ts` を実行するコマンド（`make seed`・`make staff-role`・`make typecheck-node`・`make test-firebase` など）だけが確かめます。`make emulators` など Firebase CLI だけを使うコマンドは、確かめません。

コード生成・静的解析・テスト（`make setup`・`make check`）には、Node.js は要りません。エミュレータ（`make emulators`）は Firebase CLI を使うので、`make setup-node` が要ります（別に入れた CLI を使うときは `make emulators FIREBASE=firebase`）。

### 初期データの投入・リセット

デモを初期状態に戻します。何度実行しても同じ状態になります（実行中に訪問者の書き込みが重なった場合を除きます。下の説明を参照）。

- デモ用スタッフアカウントを削除して、同じ UID・初期値で作り直します。メールアドレス・パスワード・表示名のほか、写真の URL や追加されたログイン方法なども残りません。そのあと、ほかのアカウントをすべて削除します。
  - デモ用スタッフアカウントを先に作り直すので、ほかのアカウントの削除が途中で失敗しても、スタッフはログインできます。
  - 作り直しの途中で失敗したときは、少し待ってやり直します（3 回まで）。3 回とも失敗したときだけは、デモ用スタッフアカウントがない状態でエラーで終わることがあります。もう一度実行してください。
  - 作り直すので、リセットの時点でログイン中だったデモ用スタッフも、匿名のお客さんと同じく、次のトークンの更新（最大 1 時間以内）でログイン画面に戻ります。
- 店舗の下のデータを初期状態に戻して、翌日以降の営業する 3 日ぶんのサンプル予約 4 件を入れ直します。
  - 初期データが持つドキュメント（店舗・スタッフの役割・営業時間・初期のメニューと担当者）は、消さずに初期値で上書きします。リセットの間も、スタッフの役割と設定がなくなる時間はありません。
  - それ以外（予約・占有の記録・休業日・追加されたメニューや担当者・ほかのメンバー）は、すべて消します。
  - 削除は、消すものが残っていないことを確かめられるまで繰り返します。削除の途中で訪問者が書いて、予約と占有の記録の片方だけが残ることを防ぐためです。
  - サンプル予約が訪問者の予約と同じ時間でぶつかった場合は、少し待って削除からやり直します（3 回まで）。
    3 回ともぶつかるとエラーで終わりますが、店舗の設定とスタッフの役割は初期値に戻っているので、デモは使えます。もう一度実行してください。
  - 消すものがないことを確かめたあとに書かれて、サンプル予約とぶつからなかった訪問者の予約は、次のリセットまで残ることがあります（予約と占有の記録はそろっています）。

```sh
make emulators   # 別のターミナルで起動しておく
make seed        # エミュレータを初期状態に戻す
```

デモ用スタッフアカウントの値（公開前提）は `tool/firebase/demo_staff_account.json` にあります。アプリに埋め込む値もこれと同じにします。

### スタッフの役割の付与・解除

指定したアカウントのメンバーのドキュメント（`stores/demo-store/members/{uid}`）を作る・消すスクリプトです。

```sh
make staff-role ARGS="grant --email someone@example.com"   # 付与（--uid <uid> でも指定できる）
make staff-role ARGS="revoke --email someone@example.com"  # 解除
```

スクリプトは `make` から実行します（直接実行すると、Node.js の版と依存パッケージの確認を通りません）。

### 本番に向けて実行する

どちらのスクリプトも、`TARGET=production` を付けると本物の Firebase プロジェクト（Makefile の `FIREBASE_PROJECT`。`.firebaserc` の既定のプロジェクトと同じ）に実行します。
サービスアカウントの鍵ファイルは使いません。手元からは、アプリケーションのデフォルト認証情報で認証します。

```sh
gcloud auth application-default login
gcloud auth application-default set-quota-project flutter-reservation-app-cfe3b

make seed TARGET=production
make staff-role TARGET=production ARGS="grant --email someone@example.com"
```

- 実行の前に、確認としてプロジェクト ID の入力を求めます。GitHub Actions など入力できない場所では、`ARGS` に `--yes` を足します（`make seed TARGET=production ARGS=--yes`。付けないと、何も実行せずにエラーで終わります）。
- 実行先とプロジェクトは `TARGET`・`FIREBASE_PROJECT` で指定します。同じオプションを 2 回指定すると（`ARGS` に `--target`・`--project` を書いた場合など）、何も実行せずにエラーで終わります。
- プロジェクトが決まらないとき（`--project` に空の値を渡した、`.firebaserc` に既定のプロジェクトがない）は、エラーで終わります（別のプロジェクトに接続するのを防ぐためです）。
- `set-quota-project` について: Firebase Auth のユーザー管理の API（Identity Toolkit）は、利用者の認証情報で呼ぶときに「どのプロジェクトの割り当てで呼ぶか」（quota project）の指定を求めます。
  Admin SDK は、アプリケーションのデフォルト認証情報に保存された quota project（または環境変数 `GOOGLE_CLOUD_QUOTA_PROJECT`）を `x-goog-user-project` ヘッダーで送ります（`firebase-admin` 14.5.1 のコードで確認）。
  `gcloud auth application-default login` が quota project を自動で設定することもありますが、設定されなかった場合はアカウントの一覧・削除・更新が失敗するので、上のとおり明示的に設定します。
  **この手順は、本番に向けてはまだ実行して確かめていません**（開発ではエミュレータにだけ実行しています。エミュレータには認証が不要です）。

### セキュリティルールとインデックスを本番に反映する

`firebase.json` にルール（`firestore.rules`）とインデックス（`firestore.indexes.json`）を登録しているので、**オプションなしの `firebase deploy` は、Web 版と一緒にルールとインデックスも本番に反映します。**
意図しない反映を防ぐため、対象を絞った次のコマンドを使います（本番への反映は開発者が手動で行います）。
どちらも、`tool/firebase` に入れた Firebase CLI（版を `package-lock.json` で固定したもの）で実行します。

```sh
make deploy-web     # Web 版だけをビルドして公開する（firebase deploy --only hosting）
make deploy-rules   # ルールとインデックスだけを反映する（firebase deploy --only firestore）
```

今のルールは土台だけで、店舗・メンバー・担当者以外のパスは、アプリから読み書きできません。

ルールの動きは、エミュレータでだけ確かめています。次の 2 点は、エミュレータと本番のルールのエンジンで結果が違う可能性があります（本番では確かめていません）。

- 文字列の長さ（`size()`）を UTF-16 の単位で数えること。本番が別の数え方なら、絵文字などを含む名前の上限が、アプリの入力チェックとずれます。
- 見えない文字の判定のうち、Unicode の分類（`\p{Cf}` など）に頼っている部分。

### テスト

```sh
make typecheck-node  # 型の検査
make test-rules      # セキュリティルールのテスト
make test-firebase   # セキュリティルールと、開発者用のスクリプトのテスト
make check-firebase  # 型の検査と上のテストをまとめて実行する（CI の firebase ジョブと同じ）
```

- エミュレータをテスト用に起動して実行し、終わると止めます。テスト用の設定（`firebase.test.json`）でポートを開発用と分けてあるので、`make emulators` を起動したままでも実行できます。テストどうしはポートが同じなので、2 つを同時には実行できません（別の worktree でも同じです）。
- テスト用のプロジェクト（`demo-reservation-app`）を使うので、開発用のエミュレータに保存したデータは消えません。
- 30 分の単位は、セキュリティルールでは `firestore.rules` の `slotMinutes()`、Node.js では `tool/firebase/src/constants.ts` の `SLOT_MINUTES` の 1 か所ずつにまとめています。

## 統合テスト（Web とエミュレータ）

`integration_test/reservation_test.dart` は、Web（Chrome）でアプリを起動し、Firebase のエミュレータ（Auth と Firestore）に、偽物ではない本物のリポジトリの実装で接続して確かめるテストです。次の 2 点を確かめます。

- 匿名ログインしたお客さんが、ホーム → 浮いた「予約する」→ メニュー選択 → 表の ○ → 内容の確認 → 確定 → 予約一覧と進むと、その予約が予約一覧に表示される。
- サンプル予約と同じ時間に、本物のリポジトリの実装から直接予約を作ろうとすると、枠の競合のエラーになる。

Web では `flutter test integration_test` を使えないので、ChromeDriver を起動したうえで `flutter drive` で実行します。iOS / Android では実行しません。本物の Firebase プロジェクトには接続しません（`--dart-define-from-file=config/dev.json` を付けずに実行すると、接続する前に失敗します）。
`make test` には含まれません。CI では、プルリクエストごとに `integration` ジョブで実行します。

### 準備（初回だけ）

- `make setup` と `make setup-node`（Node.js 24.12 以上・Java 21 以上が要ります。上の「開発者用のスクリプトとセキュリティルールのテスト」を参照）。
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
- テストは実行のたびに、新しい匿名のお客さんで予約を 1 件作ります（画面から、最初の週の表の 2 日目以降の最初の ○ に）。`make seed` をやり直さなくても続けて実行できますが、予約は溜まっていき、空いている時間（○）が最初の週になくなると失敗します。そのときは `make seed` で初期データを入れ直します。
