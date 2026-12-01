# 公開デモの運用

公開デモ（Web 版）の本番の準備・公開と、毎日のリセットの設定の手順です。リポジトリの所有者が行います。手元での開発は [development.md](development.md) を、実際の案件でストアに出すときの設計は [release-operations.md](release-operations.md)（このプロジェクトでは実施していない）を見てください。

本番の Firebase プロジェクトへの反映は、すべて開発者が手元で手動で行います。CI からの自動デプロイはありません（技術的な決定 36）。次の手順は、自分の環境でこのリポジトリを公開し直すときのものです。

## 1. Firebase プロジェクトを用意する

1. [Firebase コンソール](https://console.firebase.google.com/)でプロジェクトを作ります（無料プランのままで動きます）。Firestore のデータベースを作ります。
2. プロジェクト ID を、`.firebaserc` の `projects.default` と `Makefile` の `FIREBASE_PROJECT` に書きます。
3. `flutterfire configure` で、Web・iOS・Android のアプリを登録し、`lib/firebase_options.dart`・`firebase.json` の `flutter` の欄・`ios/Runner/GoogleService-Info.plist`・`android/app/google-services.json` を作り直します。
4. Authentication の「ログイン方法」で、**メールアドレスとパスワード**と**匿名**を有効にします。
5. Authentication の「設定」→「ユーザー アクション」を次のようにします（技術的な決定 17）。
   - **「削除を許可する」をオフ**: デモ用スタッフアカウントの値は公開しているので、その値で Auth の API を直接呼んでアカウントを削除されないようにするためです。アプリからのアカウントの削除はありません。Admin SDK での削除（毎日のリセット）には影響しません。
   - **「作成（登録）を許可する」はオン**: 匿名ログイン（お客さんとして試す）に要ります。
   - **「メール列挙保護」はオン**: ログインの失敗は、パスワード違いとアカウントなしを区別せずに同じ案内になります。
   - パスワードの変更は、この設定では防げません。毎日のリセットでアカウントを作り直して元に戻します。
6. 初期データを入れます（下の「スクリプトを本番に向けて実行する」）。

## 2. Web 版とセキュリティルールを公開する

`firebase.json` にルール（`firestore.rules`）とインデックス（`firestore.indexes.json`）を登録しているので、**オプションなしの `firebase deploy` は、Web 版と一緒にルールとインデックスも本番に反映します。**
意図しない反映を防ぐため、対象を絞った次のコマンドを使います。どちらも、`tool/firebase` に入れた Firebase CLI（版を `package-lock.json` で固定したもの）で実行します。初回は `tool/firebase/node_modules/.bin/firebase login` でログインしておきます。

```sh
make deploy-rules   # ルールとインデックスだけを反映する（firebase deploy --only firestore）
make deploy-web     # Web 版をビルドして公開する（firebase deploy --only hosting）
make preview        # 公開中のデモを置き換えずに、7 日間有効なプレビュー用 URL に公開する
```

`make deploy-web` と `make preview` は、どちらもビルドの前にパッケージの取得（`pubspec.lock` のとおり）とコード生成を行います。main を取り込んだあとに `make gen` を忘れても、生成ファイルが足りずに失敗することはありません。`pubspec.lock` と `pubspec.yaml` が食い違っているときは、ロックと違う版で公開しないよう、ビルドの前に止まります（`make setup` で解決し直してから実行します）。

ルールを変えたときは、アプリより先にルールを反映します（新しいアプリが、古いルールで拒否される書き込みをしないように）。

ルールの動きは、エミュレータでだけ確かめています。次の 2 点は、エミュレータと本番のルールのエンジンで結果が違う可能性があります（本番では確かめていません）。

- 文字列の長さ（`size()`）を UTF-16 の単位で数えること。本番が別の数え方なら、絵文字などを含む名前の上限が、アプリの入力チェックとずれます。
- 見えない文字の判定のうち、Unicode の分類（`\p{Cf}` など）に頼っている部分。

## 3. スクリプトを本番に向けて実行する

開発者用のスクリプト（`make seed`・`make staff-role`。中身は [development.md](development.md#4-開発者用のスクリプト)）は、`TARGET=production` を付けると本物の Firebase プロジェクト（`Makefile` の `FIREBASE_PROJECT`）に実行します。
**サービスアカウントの鍵ファイルは使いません。** 手元からは、アプリケーションのデフォルト認証情報で認証します。

```sh
gcloud auth application-default login
gcloud auth application-default set-quota-project flutter-reservation-app-cfe3b   # 必要なとき（下の説明）

make seed TARGET=production
make staff-role TARGET=production ARGS="grant --email someone@example.com"
```

- 実行の前に、確認としてプロジェクト ID の入力を求めます。入力できない場所では、`ARGS` に `--yes` を足します（`make seed TARGET=production ARGS=--yes`。付けないと、何も実行せずにエラーで終わります）。
- 認証情報がサービスアカウントの鍵ファイル（環境変数 `GOOGLE_APPLICATION_CREDENTIALS` が鍵ファイルを指している、など）のときは、接続する前にエラーで止まります（技術的な決定 14）。
- 実行先とプロジェクトは `TARGET`・`FIREBASE_PROJECT` で指定します。同じオプションを 2 回指定すると（`ARGS` に `--target`・`--project` を書いた場合など）、何も実行せずにエラーで終わります。
- プロジェクトが決まらないとき（`--project` に空の値を渡した、`.firebaserc` に既定のプロジェクトがない）は、エラーで終わります（別のプロジェクトに接続するのを防ぐためです）。
- `set-quota-project` について: Firebase Auth のユーザー管理の API（Identity Toolkit）は、利用者の認証情報で呼ぶときに「どのプロジェクトの割り当てで呼ぶか」（quota project）の指定を求めます。
  Admin SDK は、アプリケーションのデフォルト認証情報に保存された quota project（または環境変数 `GOOGLE_CLOUD_QUOTA_PROJECT`）を `x-goog-user-project` ヘッダーで送ります（`firebase-admin` 14.5.1 のコードで確認）。
  `gcloud auth application-default login` が quota project を自動で設定することもありますが、設定されなかった場合はアカウントの一覧・削除・更新が失敗するので、上のとおり明示的に設定します。GitHub Actions の定期実行（サービスアカウントとして呼ぶ）では要りません。
- 本番に向けた `make seed` は、GitHub Actions の毎日のリセット（サービスアカウントとして、Workload Identity 連携で認証）で、2026-11-21 に実行して確かめました（下の「5. 毎日のリセット」）。
- **手元から（利用者の認証情報で）本番に向けて実行する手順と、`set-quota-project` の手順は、まだ実行して確かめていません。** 初めて実行したときに、結果をこの文書に反映します。

## 4. `main` ブランチを保護し、リポジトリを公開する

1. Settings → Branches（または Rules）で `main` に保護を付けます（技術的な決定 40）。
   - 直接のプッシュを禁止し、プルリクエストを必須にする
   - 必須のステータスチェックに、CI の `check`・`firebase`・`integration` を指定する
   - マージの方法はスカッシュマージだけにする。承認者の人数の条件は付けない（1 人での開発のため）
2. Settings → General の「Danger Zone」で、リポジトリを公開（Public）に切り替えます。カバー率のバッジは、公開してから表示されます。

## 5. 毎日のリセット

[.github/workflows/reset-demo.yml](../.github/workflows/reset-demo.yml) が、毎日 0:17（日本時間）に `make seed TARGET=production ARGS=--yes` を実行して、公開デモを初期状態に戻します（リセットの中身は [development.md の「初期データの投入・リセット」](development.md#初期データの投入リセット)、処理の順番は [architecture.md の「毎日のリセット」](architecture.md#毎日のリセット)）。
GitHub の画面の Actions → 「公開デモのリセット」→ **Run workflow**（`main` を選ぶ）から、手動でも実行できます。

- GitHub の定期実行は、混み具合で数時間遅れることや、実行されないことがあります。2026 年 11 月は、5 時間 45 分〜8 時間半ほど遅れ、遅れると朝 9 時ごろに動きました。動かなかった日もありました（[#69](https://github.com/appforet/flutter-reservation-app/issues/69)）。時刻や分を変えても遅れは減らず、同じ時期に、ほかのリポジトリでも同じような遅れが報告されています。
  0:17 に 1 回だけ動かし、遅れて朝にリセットが済むことは許容しています（[#83](https://github.com/appforet/flutter-reservation-app/issues/83)）。前日の 23 時台に動かす案は、遅れたかどうかで、サンプル予約の 1 日目が訪問者から見て当日にも翌日にもなるので採っていません。
- 時刻は、`timezone: Asia/Tokyo` を付けて日本時間で書いています。毎時 0 分は定期実行が集中しやすいので避けています。
- GitHub Actions から Firebase への認証には、**Workload Identity 連携**を使います。GitHub が実行ごとに発行する ID トークンを、Google Cloud のサービスアカウントの短時間だけ有効な認証情報に替えるので、**鍵ファイルを作らず、シークレットにも何も置きません。**
- リポジトリの変数（下の手順の 4）を両方登録するまでは、定期実行はジョブを飛ばします（失敗の通知は出ません）。手動の実行は、変数がないときや、`main` 以外のブランチを選んだときに失敗します。

### 設定の手順

Google Cloud 側の設定は、[Cloud Shell](https://shell.cloud.google.com/) か、`gcloud auth login` した手元で行います。値は自分のものに替えてください。

```sh
PROJECT_ID=flutter-reservation-app-cfe3b
REPO=appforet/flutter-reservation-app   # 「オーナー/リポジトリ名」
# リポジトリの ID（名前を変えても変わらない）。gh がない場所では、手元で gh api repos/<オーナー>/<リポジトリ名> --jq .id を実行して値を書く。
REPO_ID="$(gh api "repos/${REPO}" --jq .id)"
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
SA="demo-reset@${PROJECT_ID}.iam.gserviceaccount.com"

# 1. 使う API を有効にする
gcloud services enable iamcredentials.googleapis.com sts.googleapis.com --project="$PROJECT_ID"

# 2. Workload Identity のプールと、GitHub を信頼するプロバイダーを作る。
#    連携の条件（attribute-condition）で、このリポジトリの main ブランチの、リセットのワークフローからの実行だけを受け付ける。
#    リポジトリは名前ではなく ID で照らし合わせる（名前の変更や移管のあとに、同じ名前で作られた別のリポジトリを通さないため）。
gcloud iam workload-identity-pools create github \
  --project="$PROJECT_ID" --location=global --display-name="GitHub Actions"
gcloud iam workload-identity-pools providers create-oidc reservation-app \
  --project="$PROJECT_ID" --location=global --workload-identity-pool=github \
  --issuer-uri="https://token.actions.githubusercontent.com" \
  --attribute-mapping="google.subject=assertion.sub,attribute.repository_id=assertion.repository_id,attribute.ref=assertion.ref" \
  --attribute-condition="assertion.repository_id == '${REPO_ID}' && assertion.ref == 'refs/heads/main' && assertion.workflow_ref == '${REPO}/.github/workflows/reset-demo.yml@refs/heads/main'"

# 3. リセット専用のサービスアカウントを作り、Firebase Auth のユーザー管理と Firestore の読み書きの権限だけを与える。
#    鍵は作らない（gcloud iam service-accounts keys create は実行しない）。
gcloud iam service-accounts create demo-reset --project="$PROJECT_ID" --display-name="公開デモのリセット"
gcloud projects add-iam-policy-binding "$PROJECT_ID" --member="serviceAccount:${SA}" --role=roles/firebaseauth.admin --condition=None
gcloud projects add-iam-policy-binding "$PROJECT_ID" --member="serviceAccount:${SA}" --role=roles/datastore.user --condition=None
#    このリポジトリ（から連携の条件を通った実行）だけが、このサービスアカウントとして動けるようにする。
gcloud iam service-accounts add-iam-policy-binding "$SA" --project="$PROJECT_ID" \
  --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github/attribute.repository_id/${REPO_ID}"

# 4. ワークフローが読むリポジトリの変数を登録する（秘密の値ではないので、シークレットではなく変数にする）。
gh variable set GCP_WORKLOAD_IDENTITY_PROVIDER --repo "$REPO" \
  --body "projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github/providers/reservation-app"
gh variable set GCP_SERVICE_ACCOUNT --repo "$REPO" --body "$SA"
```

設定のあと、Actions → 「公開デモのリセット」→ **Run workflow** で 1 回実行し、成功することを確かめます（この手順で設定し、2026-11-21 に成功を確かめています）。

- `--condition=None` は、プロジェクトにすでに条件付きの権限があるときに、条件を付けるかを聞かれて止まらないようにするためのものです。
- サービスアカウントを作った直後は、権限の付与で「サービスアカウントが存在しない」と出ることがあります。30 秒ほど待ってから、その行を実行し直します。
- 手元の `gcloud` で行うときは、ほかのプロジェクトの設定を書き換えないよう、このプロジェクト用の構成を作ってから行うと安全です（`gcloud config configurations create reservation-app` → `gcloud auth login` → `gcloud config set project <プロジェクト ID>`）。

この設定で、必ず押さえておく点が 3 つあります（技術的な決定 22）。

1. **連携の条件に、自分のリポジトリの ID・`main` ブランチ・リセットのワークフローを指定する。** 上の `--attribute-condition` です。ほかのリポジトリや、`main` 以外のブランチ・プルリクエスト、`main` にある別のワークフローからの実行は、トークンを替えられません。リポジトリは ID で照らし合わせるので、名前を変えた・移したあとに同じ名前で作られた別のリポジトリは通りません。名前を変えた・移したとき、ワークフローのファイル名を変えたときは、`workflow_ref` の条件を直します。
2. **連携先に与える権限は、Firebase Auth のユーザー管理（`roles/firebaseauth.admin`）と Firestore の読み書き（`roles/datastore.user`）だけにする。** プロジェクトの所有者・編集者の権限は与えません。漏れても、Hosting・ルール・課金の設定は変えられません。
3. **`main` のワークフローを書き換えられる人が、この権限を使えることになる。** 連携の条件でワークフローを `reset-demo.yml` に絞っていますが、`main` へのマージには承認の条件を付けていないので、リポジトリへの書き込みの権限を持つ人は、`reset-demo.yml` を書き換えたプルリクエストをマージして、全アカウントの削除や Firestore の書き換えができます。書き込みの権限を渡す相手を絞ってください。

### 定期実行が止まったとき（60 日間動きがないとき）

公開リポジトリでは、リポジトリに 60 日間動き（コミットなど）がないと、GitHub が定期実行のワークフローを自動で止めます（技術的な決定 23）。止まると、デモは初期状態に戻らなくなります。再開は次のどちらかです。

- GitHub の画面の Actions → 「公開デモのリセット」に出る **Enable workflow** を押す（`gh workflow enable reset-demo.yml` でも同じ）。すぐに戻したいときは、続けて **Run workflow** で手動で実行する。
- 手元からスクリプトを実行する（`make seed TARGET=production`。上の「スクリプトを本番に向けて実行する」）。これはその場で 1 回戻すだけで、定期実行は再開しないので、あわせて上の再開も行います。
