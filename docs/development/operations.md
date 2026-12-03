# 公開デモの運用

公開デモ（Web 版）の本番の準備・公開と、毎日のリセットの設定の手順です。リポジトリの所有者が行います。手元での開発は [development.md](development.md)、実際の案件でストアに出すときの設計は [release-operations.md](release-operations.md)（このプロジェクトでは実施していない）にあります。

本番への反映は、すべて手元から手動で行います。CI からの自動デプロイはありません（技術的な決定 36）。以下は、自分の環境でこのリポジトリを公開し直すときの手順です。

## 1. Firebase プロジェクトを用意する

1. [Firebase コンソール](https://console.firebase.google.com/)でプロジェクトと Firestore のデータベースを作ります（無料プランのままで動きます）。
2. プロジェクト ID を、`.firebaserc` の `projects.default` と `Makefile` の `FIREBASE_PROJECT` に書きます。
3. `flutterfire configure` で Web・iOS・Android を登録し、`lib/firebase_options.dart`・`firebase.json` の `flutter` の欄・`ios/Runner/GoogleService-Info.plist`・`android/app/google-services.json` を作り直します。
4. Authentication の「ログイン方法」で、**メールアドレスとパスワード**と**匿名**を有効にします。
5. Authentication の「設定」→「ユーザー アクション」を次のようにします（技術的な決定 17）。

   | 設定 | 値 | 理由 |
   | --- | --- | --- |
   | 削除を許可する | **オフ** | 公開している値で、デモ用スタッフアカウントを消されないようにする |
   | 作成（登録）を許可する | オン | 匿名ログイン（お客さんとして試す）に要る |
   | メール列挙保護 | オン | ログインの失敗を、パスワード違いとアカウントなしで区別しない |

   - 「削除を許可する」をオフにしても、アプリからの削除はなく、Admin SDK での削除（毎日のリセット）には影響しません。
   - パスワードの変更はこの設定では防げないので、毎日のリセットで作り直して戻します。
6. 初期データを入れます（[下の 3.](#3-スクリプトを本番に向けて実行する)）。

## 2. Web 版とセキュリティルールを公開する

`firebase.json` にルールとインデックスを登録しているので、**オプションなしの `firebase deploy` は、Web 版と一緒にルールとインデックスも反映します。** 意図しない反映を防ぐため、対象を絞った次のコマンドを使います。

```sh
make deploy-rules   # ルールとインデックスだけ（firebase deploy --only firestore）
make deploy-web     # Web 版をビルドして公開する（firebase deploy --only hosting）
make preview        # 公開中のデモを置き換えず、7 日間有効なプレビュー用 URL に公開する
```

- どれも `tool/firebase` に入れた Firebase CLI（版を固定したもの）で動きます。初回は `tool/firebase/node_modules/.bin/firebase login` でログインします。
- `deploy-web` と `preview` は、ビルドの前にパッケージの取得（`pubspec.lock` のとおり）とコード生成を行うので、`make gen` を忘れても、生成ファイルが足りずに失敗することはありません。`pubspec.lock` と `pubspec.yaml` が食い違っているときは、ロックと違う版で公開しないよう止まります（`make setup` で解決し直してから実行）。
- ルールを変えたときは、アプリより先にルールを反映します。新しいアプリが、古いルールに拒否される書き込みをしないようにするためです。

ルールの動きはエミュレータでだけ確かめています。次の 2 つは、本番のエンジンで結果が違う可能性があります（本番では確かめていない）。

- 文字列の長さ（`size()`）を UTF-16 の単位で数えること。違えば、絵文字などを含む名前の上限が、アプリの入力チェックとずれます。
- 見えない文字の判定のうち、Unicode の分類（`\p{Cf}` など）に頼る部分。

## 3. スクリプトを本番に向けて実行する

開発者用のスクリプト（`make seed`・`make staff-role`。中身は [development.md](development.md#4-開発者用のスクリプト)）は、`TARGET=production` を付けると `Makefile` の `FIREBASE_PROJECT` に実行します。**サービスアカウントの鍵ファイルは使わず**、アプリケーションのデフォルト認証情報で認証します。

```sh
gcloud auth application-default login
gcloud auth application-default set-quota-project flutter-reservation-app-cfe3b   # 必要なとき（下の説明）

make seed TARGET=production
make staff-role TARGET=production ARGS="grant --email someone@example.com"
```

- 実行先とプロジェクトは `TARGET`・`FIREBASE_PROJECT` で指定します。
- 実行の前に、確認としてプロジェクト ID の入力を求めます。入力できない場所では `ARGS=--yes` を足します（付けないと、何もせずに止まります）。
- 次のときは、接続する前に何もせずに止まります。
  - 認証情報が鍵ファイルのとき（`GOOGLE_APPLICATION_CREDENTIALS` が鍵ファイルを指しているなど。技術的な決定 14）
  - 同じオプションを 2 回指定したとき（`ARGS` に `--target`・`--project` を書いたなど）
  - プロジェクトが決まらないとき（`--project` が空、`.firebaserc` に既定がない）。別のプロジェクトに接続するのを防ぐためです。
- `set-quota-project` について: Auth のユーザー管理の API（Identity Toolkit）は、利用者の認証情報で呼ぶとき、どのプロジェクトの割り当てで呼ぶか（quota project）を求めます。Admin SDK は、デフォルト認証情報に保存された quota project（か `GOOGLE_CLOUD_QUOTA_PROJECT`）を `x-goog-user-project` ヘッダーで送ります（`firebase-admin` 14.5.1 で確認）。`login` で自動で設定されないと、アカウントの一覧・削除・更新が失敗するので、明示的に設定します。GitHub Actions（サービスアカウント）では要りません。
- 本番に向けた `make seed` は、毎日のリセット（Workload Identity 連携）で 2026-11-21 に確かめました。**手元から（利用者の認証情報で）実行する手順と `set-quota-project` は、まだ確かめていません。** 初めて実行したら、結果をこの文書に書きます。

## 4. `main` ブランチを保護し、リポジトリを公開する

1. Settings → Branches（または Rules）で `main` を保護します（技術的な決定 40）。
   - 直接のプッシュを禁止し、PR を必須にする
   - 必須のチェックに、CI の `check`・`firebase`・`integration` を指定する
   - マージはスカッシュだけにする。承認者の人数の条件は付けない（1 人での開発のため）
2. Settings → General の「Danger Zone」で、公開（Public）に切り替えます。カバー率のバッジは、公開してから出ます。

## 5. 毎日のリセット

[reset-demo.yml](../../.github/workflows/reset-demo.yml) が、毎日 0:17（日本時間）に `make seed TARGET=production ARGS=--yes` を実行して、公開デモを初期状態に戻します。中身は [development.md](development.md#初期データの投入リセット)、順番は [architecture.md](../3-detailed-design/architecture.md#毎日のリセット) にあります。Actions → 「公開デモのリセット」→ **Run workflow**（`main`）で手動でも実行できます。

- GitHub の定期実行は、数時間遅れたり、動かなかったりします。2026 年 11 月は 5 時間 45 分〜8 時間半遅れ、朝 9 時ごろに動きました。動かない日もありました（[#69](https://github.com/appforet/flutter-reservation-app/issues/69)）。時刻を変えても遅れは減らず、同じ時期にほかのリポジトリでも同じ遅れが報告されていました。
- 0:17 に 1 回だけ動かし、遅れて朝に済むことは許容しています（[#83](https://github.com/appforet/flutter-reservation-app/issues/83)）。前日の 23 時台に動かす案は、遅れたかどうかで、サンプル予約の 1 日目が訪問者から見て当日にも翌日にもなるので採っていません。
- 時刻は `timezone: Asia/Tokyo` で書いています。毎時 0 分は混みやすいので避けています。
- 認証は **Workload Identity 連携**です。GitHub が実行ごとに出す ID トークンを、サービスアカウントの短時間だけ有効な認証情報に替えるので、**鍵ファイルを作らず、シークレットにも何も置きません。**
- リポジトリの変数（下の手順の 4）を両方登録するまでは、定期実行はジョブを飛ばします（失敗の通知は出ません）。手動の実行は、変数がないときや、`main` 以外を選んだときに失敗します。

### 設定の手順

[Cloud Shell](https://shell.cloud.google.com/) か、`gcloud auth login` した手元で行います。値は自分のものに替えてください。手元で行うときは、ほかのプロジェクトの設定を書き換えないよう、専用の構成を作ってから行うと安全です（`gcloud config configurations create reservation-app` → `gcloud auth login` → `gcloud config set project <プロジェクト ID>`）。

```sh
PROJECT_ID=flutter-reservation-app-cfe3b
REPO=appforet/flutter-reservation-app   # 「オーナー/リポジトリ名」
# リポジトリの ID（名前を変えても変わらない）。gh がない場所では、手元で gh api repos/<オーナー>/<リポジトリ名> --jq .id を実行して値を書く
REPO_ID="$(gh api "repos/${REPO}" --jq .id)"
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
SA="demo-reset@${PROJECT_ID}.iam.gserviceaccount.com"

# 1. 使う API を有効にする
gcloud services enable iamcredentials.googleapis.com sts.googleapis.com --project="$PROJECT_ID"

# 2. プールと、GitHub を信頼するプロバイダーを作る。
#    このリポジトリの main の、リセットのワークフローからの実行だけを受け付ける。
#    リポジトリは名前ではなく ID で照らし合わせる（名前の変更や移管のあと、同じ名前の別のリポジトリを通さないため）
gcloud iam workload-identity-pools create github \
  --project="$PROJECT_ID" --location=global --display-name="GitHub Actions"
gcloud iam workload-identity-pools providers create-oidc reservation-app \
  --project="$PROJECT_ID" --location=global --workload-identity-pool=github \
  --issuer-uri="https://token.actions.githubusercontent.com" \
  --attribute-mapping="google.subject=assertion.sub,attribute.repository_id=assertion.repository_id,attribute.ref=assertion.ref" \
  --attribute-condition="assertion.repository_id == '${REPO_ID}' && assertion.ref == 'refs/heads/main' && assertion.workflow_ref == '${REPO}/.github/workflows/reset-demo.yml@refs/heads/main'"

# 3. リセット専用のサービスアカウントに、Auth のユーザー管理と Firestore の読み書きだけを与える。
#    鍵は作らない（keys create は実行しない）
gcloud iam service-accounts create demo-reset --project="$PROJECT_ID" --display-name="公開デモのリセット"
gcloud projects add-iam-policy-binding "$PROJECT_ID" --member="serviceAccount:${SA}" --role=roles/firebaseauth.admin --condition=None
gcloud projects add-iam-policy-binding "$PROJECT_ID" --member="serviceAccount:${SA}" --role=roles/datastore.user --condition=None
#    このリポジトリ（から条件を通った実行）だけが、このサービスアカウントとして動けるようにする
gcloud iam service-accounts add-iam-policy-binding "$SA" --project="$PROJECT_ID" \
  --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github/attribute.repository_id/${REPO_ID}"

# 4. ワークフローが読む変数を登録する（秘密の値ではないので、シークレットではなく変数）
gh variable set GCP_WORKLOAD_IDENTITY_PROVIDER --repo "$REPO" \
  --body "projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github/providers/reservation-app"
gh variable set GCP_SERVICE_ACCOUNT --repo "$REPO" --body "$SA"
```

設定のあと、**Run workflow** で 1 回実行して成功を確かめます（この手順で 2026-11-21 に確かめています）。

- `--condition=None` は、すでに条件付きの権限があるとき、聞かれて止まらないようにするためです。
- サービスアカウントを作った直後は、「存在しない」と出ることがあります。30 秒ほど待って、その行をやり直します。

必ず押さえておく点が 3 つあります（技術的な決定 22）。

1. **連携の条件に、リポジトリの ID・`main`・リセットのワークフローを指定する。** 上の `--attribute-condition` です。ほかのリポジトリ・ブランチ・PR・`main` の別のワークフローからは、トークンを替えられません。ID で照らし合わせるので、名前を変えた・移したあとに同じ名前で作られた別のリポジトリも通りません。名前を変えた・移したとき、ワークフローのファイル名を変えたときは、`workflow_ref` の条件を直します。
2. **与える権限は、Auth のユーザー管理（`roles/firebaseauth.admin`）と Firestore の読み書き（`roles/datastore.user`）だけにする。** 所有者・編集者の権限は与えないので、漏れても Hosting・ルール・課金は変えられません。
3. **`main` のワークフローを書き換えられる人が、この権限を使える。** 連携の条件でワークフローを `reset-demo.yml` に絞っていても、`main` へのマージに承認の条件を付けていないので、書き込みの権限を持つ人は、`reset-demo.yml` を書き換えた PR をマージして、全アカウントの削除や Firestore の書き換えができます。書き込みの権限を渡す相手を絞ってください。

### 定期実行が止まったとき

公開リポジトリでは、60 日間動き（コミットなど）がないと、GitHub が定期実行を自動で止めます（技術的な決定 23）。止まると、デモは初期状態に戻らなくなります。再開は次のどちらかです。

- Actions → 「公開デモのリセット」の **Enable workflow** を押す（`gh workflow enable reset-demo.yml` でも同じ）。すぐ戻したいときは、続けて **Run workflow** で実行する。
- 手元から `make seed TARGET=production` を実行する（[上の 3.](#3-スクリプトを本番に向けて実行する)）。これはその場で 1 回戻すだけで、定期実行は再開しないので、上の再開もあわせて行う。
