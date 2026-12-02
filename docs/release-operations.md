# リリースと鍵の管理の方針

> **このプロジェクトでは実施していません。**
> このアプリはストアに出さず、TestFlight などでの配布もしません。CI からの自動デプロイも作りません（仕様書 #1 の技術的な決定 35・36）。
> Web 版の公開（`make deploy-web`。中身は `firebase deploy --only hosting`）は、開発者が手元で手動で行います。`--only` を付けないと、Firestore のセキュリティルールとインデックスも一緒に本番に反映されます（[operations.md](operations.md#2-web-版とセキュリティルールを公開する) の「Web 版とセキュリティルールを公開する」）。
> この文書は、**実際の案件でモバイルアプリ（iOS / Android）と Web を出すなら、どう進めて、鍵をどう管理するか**の設計です。他のプロジェクトにもそのまま使えるように、このプロジェクトに固有の値はできるだけ入れていません。

## 1. 前提と方針

- **main にマージしても、デプロイはしない。** main へのマージで動くのは、検査（[CI](../.github/workflows/ci.yml)）だけ。
- **テスト版のアップロードは手動で行う。** GitHub Actions の手動のボタン（`workflow_dispatch`）から、TestFlight と Google Play の内部テストへ上げる。モバイルアプリのテスト版は毎日出すものではないので、マージのたびに自動で上げることはしない。
- **本番の公開は人が行う。** 審査への提出と公開は、App Store Connect と Google Play Console の画面から人が行う。CI に渡す鍵には、本番に出す権限を持たせない（[5. 必要な鍵](#5-必要な鍵の一覧)）。
- **CI が使う鍵は、GitHub の Environment secrets にだけ登録する。** 開発者の Mac やリポジトリには、配布用の鍵を置かない。ビルドと署名は CI だけで行う。Secrets はあとから読み出せないので、鍵の元のファイルは、予備として鍵の管理者だけが開けるパスワード管理ツールに 1 部だけ保管する（[8.](#8-鍵をなくしたとき漏れたとき)）。

| 操作 | 誰が・何が行うか | きっかけ |
| --- | --- | --- |
| 検査（解析・テスト・Web のビルド） | CI | PR・main へのマージ |
| テスト版のアップロード（TestFlight・内部テスト） | CI | 決めた人が手動のボタンを押す |
| 審査への提出・本番の公開 | 人（ストアの管理画面） | 人が決める |
| タグと GitHub の Releases | 人 | 公開したあと |

## 2. ブランチとタグ

### ブランチは GitHub Flow

ブランチは **main と作業ブランチの 2 種類だけ**にします（GitHub Flow）。develop のような中間のブランチは作りません。

1. main から作業ブランチを作る（例: `feat/12-menu-edit`）
2. PR を出し、CI とレビューを通す
3. main にスカッシュマージし、作業ブランチを消す
4. **main はいつでも出せる状態**に保つ

「いつ出すか」は、ブランチではなく、手動のボタンと人の判断で決めます。

### タグは公開した版にだけ、あとから付ける

- タグ（`v1.0.1` など）は、**ストアで公開した版のコミットにだけ**付けます。
- 審査に出す時点では付けません。リジェクトされると、公開されなかったビルドを指したタグが残ってしまうためです。
- タグはデプロイのきっかけにしません（`on: push: tags` を書かない）。**「公開中の版のコードはどれか」を正確に残すための記録**です。
- 一度付けたタグは付け直しません。直すときは番号を進めます。

### バージョン名とビルド番号

Flutter では `pubspec.yaml` の `version: 1.0.1+5` の形で書きます。番号は 2 つあります。

| 部分 | 名前 | 意味 | 変えるタイミング |
| --- | --- | --- | --- |
| `1.0.1` | バージョン名（iOS: `CFBundleShortVersionString`、Android: `versionName`） | 利用者に見える番号 | 公開する版ごとに 1 回。`pubspec.yaml` を書き換えて PR でマージする |
| `+5` | ビルド番号（iOS: `CFBundleVersion`、Android: `versionCode`） | ストアが内部で使う番号 | **アップロードのたびに増やす** |

- ストアは、**同じビルド番号の二度目のアップロードを受け付けません**（Google Play は、前より大きい `versionCode` しか受け付けません）。同じバージョン名のまま、ビルド番号だけ違うものは何個でも上げられます。
- ビルド番号は、CI の実行番号から作り、`flutter build ... --build-number="$BUILD_NUMBER"` で渡します。`pubspec.yaml` の `+` 以降は上書きされるので、ビルド番号のためにファイルを書き換えてコミットする必要はありません。

ビルド番号は、次の式で作ります（[ワークフローの例](#ワークフローの例) の「ビルド番号を決める」のステップ）。

```
ビルド番号 = (github.run_number + OFFSET) × 100 + github.run_attempt
```

| 部分 | 意味 | なぜ使うか |
| --- | --- | --- |
| `github.run_number` | そのワークフローの何番目の実行か | 新しく実行するたびに 1 増える |
| `github.run_attempt` | その実行の何回目の試行か（再実行のたびに 1 増える） | **再実行では `run_number` が変わらない**。`run_number` だけだと、例えば iOS が成功して Android が失敗したあとに「Re-run all jobs」を押すと、iOS が同じビルド番号でもう一度送られ、ストアに拒否される。試行の回数を足すことで、再実行でも番号が変わる |
| `OFFSET` | 底上げの値（初めは 0） | `run_number` はワークフローごとに 1 から数えるので、ワークフローのファイル名を変えると 1 に戻る。そのときは、それまでの番号より大きくなるよう `OFFSET` を増やす |

例えば、14 番の実行の 1 回目なら `1401`、再実行した 2 回目なら `1402` になります。番号から「何番の実行の何回目か」がわかるので、あとから元のコミットをたどれます（[7.](#タグと-releases-を付ける)）。

GitHub Actions の式（`${{ }}`）の中では足し算ができないので、計算はシェルの `$(( ))` で行います。

## 3. テスト版のアップロード

### 動かし方

- **画面から**: GitHub の Actions → 「テスト版をアップロード」→ **Run workflow** → ブランチに `main`、アップロード先を選んで実行する
- **コマンドから**:

  ```bash
  gh workflow run upload-test.yml --ref main -f platform=both
  ```

手動のボタンは、ワークフローのファイルが **main（既定のブランチ）にあるとき**だけ画面に出ます。

### ワークフローの例

`.github/workflows/upload-test.yml` に置く想定の骨組みです。考え方を示すためのもので、このままでは動きません（Flutter の準備や、署名の細かい手順は省いています）。

```yaml
name: テスト版をアップロード

on:
  workflow_dispatch:
    inputs:
      platform:
        description: アップロード先
        type: choice
        options: [both, ios, android]
        default: both

permissions:
  contents: read

env:
  # テスト版をアップロードしてよい人（GitHub のユーザー名）。
  # main のワークフローの中身で判断されるので、PR を通さずに書き換えることはできない（6. を参照）。
  ALLOWED_ACTORS: '["<GitHub のユーザー名>"]'
  # ビルド番号の底上げ。ワークフローのファイル名を変えたときに増やす（2. を参照）。
  BUILD_NUMBER_OFFSET: 0

jobs:
  ios:
    if: ${{ inputs.platform != 'android' }}
    runs-on: macos-latest       # Xcode が入っている。1 分を 10 分として数える
    environment: production     # 鍵はこの環境にだけ置く。main 以外からは渡らない
    timeout-minutes: 60
    steps:
      # 鍵を使うジョブごとに、最初のステップで確かめる。
      # 別のジョブにすると、このジョブだけを再実行したときに確認が飛ばされる（6. を参照）。
      - name: 実行してよい人か確かめる
        env:
          ACTOR: ${{ github.triggering_actor }}
        run: |
          if ! echo "$ALLOWED_ACTORS" | jq -e --arg a "$ACTOR" 'index($a)' > /dev/null; then
            echo "::error::$ACTOR はテスト版をアップロードできません"
            exit 1
          fi

      - name: ビルド番号を決める
        env:
          RUN_NUMBER: ${{ github.run_number }}
          RUN_ATTEMPT: ${{ github.run_attempt }}
        run: echo "BUILD_NUMBER=$(( (RUN_NUMBER + BUILD_NUMBER_OFFSET) * 100 + RUN_ATTEMPT ))" >> "$GITHUB_ENV"

      # 鍵を渡すジョブでは、GitHub 社のアクションも SHA で固定する（下の「鍵を渡すジョブで使う外部のアクション」を参照）。
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false   # GitHub のトークンを .git/config に残さない
      # （Flutter を入れる。.fvmrc の版に合わせ、公式のリポジトリから入れる。下の「鍵を渡すジョブで使う外部のアクション」を参照）

      # 一時的なキーチェーンを作り、配布用の証明書（.p12）とプロビジョニングプロファイルを入れる。
      # ジョブが終わればマシンごと消える。
      - name: 署名の準備
        env:
          IOS_DIST_P12_BASE64: ${{ secrets.IOS_DIST_P12_BASE64 }}
          IOS_DIST_P12_PASSWORD: ${{ secrets.IOS_DIST_P12_PASSWORD }}
          IOS_PROFILE_BASE64: ${{ secrets.IOS_PROFILE_BASE64 }}
        run: |
          # security create-keychain / security import / プロファイルを
          # ~/Library/MobileDevice/Provisioning Profiles に置く、など

      - name: ビルドする
        run: |
          flutter build ipa --release \
            --build-number="$BUILD_NUMBER" \
            --export-options-plist=ios/ExportOptions.plist

      # App Store Connect の API キー（Developer の役割）で TestFlight へ上げる。
      - name: TestFlight へアップロードする
        env:
          ASC_KEY_ID: ${{ secrets.ASC_KEY_ID }}
          ASC_ISSUER_ID: ${{ secrets.ASC_ISSUER_ID }}
          ASC_KEY_P8_BASE64: ${{ secrets.ASC_KEY_P8_BASE64 }}
        run: |
          mkdir -p ~/.appstoreconnect/private_keys
          echo "$ASC_KEY_P8_BASE64" | base64 --decode > ~/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8
          xcrun altool --upload-app -t ios -f build/ios/ipa/*.ipa \
            --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"

  android:
    if: ${{ inputs.platform != 'ios' }}
    runs-on: ubuntu-latest      # Android SDK と JDK が入っている。1 分は 1 分として数える
    environment: production
    timeout-minutes: 30
    steps:
      # （「実行してよい人か確かめる」「ビルド番号を決める」の 2 つのステップ。ios と同じ）

      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false

      # マシンに入っている JDK 17 を使う（外部のアクション actions/setup-java を使わないため）。
      # JAVA_HOME_17_X64 は、GitHub のマシンが用意している JDK 17 の場所。
      - name: JDK 17 を使う
        run: echo "JAVA_HOME=$JAVA_HOME_17_X64" >> "$GITHUB_ENV"
      # （Flutter を入れる。ios と同じ）

      # アップロード鍵（.jks）と android/key.properties を作る。どちらもリポジトリには含めない。
      - name: 署名の準備
        env:
          ANDROID_UPLOAD_JKS_BASE64: ${{ secrets.ANDROID_UPLOAD_JKS_BASE64 }}
          ANDROID_KEY_PROPERTIES: ${{ secrets.ANDROID_KEY_PROPERTIES }}
        run: |
          echo "$ANDROID_UPLOAD_JKS_BASE64" | base64 --decode > android/app/upload.jks
          echo "$ANDROID_KEY_PROPERTIES" > android/key.properties

      - name: ビルドする
        run: flutter build appbundle --release --build-number="$BUILD_NUMBER"

      # Google Play の内部テストへ上げる。外部のアクションはコミットの SHA で固定する。
      # （例: r0adkll/upload-google-play。track: internal。サービスアカウントの JSON を渡す）
```

- `secrets.*` の名前は例です。登録していない名前を読むとエラーにならず空の文字列になるので、登録した名前と一致させます。
- このワークフロー（鍵を渡すジョブ）では、アクションは GitHub 社のものも含めてコミットの SHA で固定します（タグの付け替えで中身が変わるのを防ぐため）。SHA の更新は Dependabot に任せ、PR で中身を確かめてからマージします。
- 失敗したときは、再実行（Re-run）しても、新しく実行し直してもかまいません。ビルド番号に試行の回数が入っているので、どちらでも番号は重なりません。片方のプラットフォームだけを出し直したいときは、新しく実行して、アップロード先にそのプラットフォームを選ぶ方がわかりやすいです。
- Google Play では、**最初の 1 回は Play Console の画面から手でアップロード**する必要があります。API からのアップロードは、アプリが登録されたあとから使えます。

### 鍵を渡すジョブで使う外部のアクション

外部のアクションは、そのジョブに渡された Secrets を読めます。作者のアカウントが乗っ取られて中身を書き換えられると、鍵を盗まれます（2025 年 3 月の `tj-actions/changed-files` では、タグが悪意のあるコミットに付け替えられ、多くのリポジトリで Secrets がログに書き出されました）。SHA で固定していれば付け替えの影響は受けませんが、**鍵を渡すジョブでは、外部のアクションそのものをできるだけ減らし、残すものは GitHub 社のものも SHA で固定します**。

| ジョブ | アクションの使い方 | 理由 |
| --- | --- | --- |
| CI（[ci.yml](../.github/workflows/ci.yml)。鍵なし） | `subosito/flutter-action` を SHA で固定して使う（指定は [setup-flutter/action.yml](../.github/actions/setup-flutter/action.yml) の 1 か所）。GitHub 社のアクションはタグで指定 | キャッシュがあり速い。`permissions: contents: read` で Secrets も渡していないので、取られて困るものがほとんどない |
| テスト版のアップロード（鍵あり） | `actions/checkout` だけを SHA で固定して使う。**Flutter は公式のリポジトリから直接入れ**、JDK はマシンに入っているものを使う | 鍵のあるところで動く外部のコードを減らす。Flutter のキャッシュがない分、毎回 1〜2 分ほど遅くなる |

Flutter の公式（Google）が出している、Flutter を入れるアクションはありません（`subosito/flutter-action` は個人が作ったもの。`dart-lang/setup-dart` は Dart の公式だが、Flutter は入らない）。公式のリポジトリから入れるときは、次のように書きます。

```yaml
      - name: Flutter を入れる（公式のリポジトリから、.fvmrc の版）
        run: |
          version="$(jq -er '.flutter' .fvmrc)"
          git clone --depth 1 --branch "$version" https://github.com/flutter/flutter.git "$HOME/flutter"
          echo "$HOME/flutter/bin" >> "$GITHUB_PATH"
      - run: flutter --version
```

- `--branch "$version"` で、Flutter の公式のリポジトリの、版のタグ（例: `3.47.5`）を取り出します。
- `$GITHUB_PATH` に書いたフォルダは、**次のステップから** `flutter` コマンドの場所として使われます（同じステップの中ではまだ使えないので、確認は次のステップで行います）。

Google Play へのアップロードに外部のアクション（`r0adkll/upload-google-play` など）を使う場合も、SHA で固定し、固定した時点のコードを読んで確かめてから使います。外部のアクションを避けたいときは、Google Play Developer API を自分で呼ぶ（Google の公式のライブラリを使う小さなスクリプトを書く）こともできます。

## 4. 鍵の置き場所

### Environment secrets にだけ置く

GitHub の Secrets には 2 種類あります。

| | Repository secrets | Environment secrets |
| --- | --- | --- |
| 設定する場所 | Settings → Secrets and variables → Actions | Settings → Environments → `production` |
| 渡されるジョブ | すべてのワークフローのすべてのジョブ | `environment: production` と書いたジョブだけ |
| 使えるブランチを限れるか | 限れない | 限れる（Deployment branches and tags） |

**ストアの鍵は Environment secrets にだけ置き、Repository secrets には置きません。**

- Repository secrets は、**どのブランチのワークフローにも渡ります**。Write の権限がある人なら、自分の作業ブランチに「Secrets を外へ送る」ワークフローを書いてプッシュするだけで、鍵を取り出せてしまいます。
- Environment secrets は、Deployment branches で `main` だけに限れば、**作業ブランチのワークフローには渡りません**。作業ブランチで `environment: production` と書いても、ジョブが始まる前に止められます。main はルールセットで守っている（PR と CI の通過が必須）ので、main のワークフローを勝手に書き換えることもできません。

### 設定の手順

1. Settings → Environments → **New environment** → 名前を `production` にする
2. **Deployment branches and tags** を **Selected branches and tags** にし、`main` を追加する
3. 同じ画面の **Environment secrets** に、[5. 必要な鍵](#5-必要な鍵の一覧) を登録する
4. Repository secrets に、ストアの鍵が残っていないことを確かめる

ファイル（.p12・.jks・.p8・プロファイル）は、`base64` で文字列にしてから登録します。

```bash
base64 -i dist.p12 | pbcopy   # macOS。クリップボードに入るので、そのまま貼り付ける
```

## 5. 必要な鍵の一覧

### iOS

| 名前（例） | 中身 | 作る場所 | 権限・注意 |
| --- | --- | --- | --- |
| `IOS_DIST_P12_BASE64` / `IOS_DIST_P12_PASSWORD` | 配布用の証明書（Apple Distribution）と秘密鍵を書き出した .p12 と、そのパスワード | Apple Developer → Certificates | チームで作れる数に上限がある |
| `IOS_PROFILE_BASE64` | App Store 配布用のプロビジョニングプロファイル | Apple Developer → Profiles | 証明書を作り直したら、プロファイルも作り直す |
| `ASC_KEY_ID` / `ASC_ISSUER_ID` / `ASC_KEY_P8_BASE64` | App Store Connect の API キー（.p8）、キー ID、発行者 ID | App Store Connect → ユーザとアクセス → 統合 | **役割は Developer にする** |

**API キーを Developer の役割にする理由**: Developer の役割では、TestFlight へのアップロードはできますが、**審査への提出と公開はできません**。鍵が漏れても、勝手に公開されることはありません。「公開は人が行う」を、運用の決まりだけでなく**鍵の権限で保証**できます。

| 操作 | Developer | App Manager | Admin |
| --- | --- | --- | --- |
| TestFlight へのアップロード | できる | できる | できる |
| 審査への提出・公開 | **できない** | できる | できる |
| 証明書の作成・取り消し | できない | できない | できる |

Xcode のクラウド署名（`-allowProvisioningUpdates` と API キー）を使えば、.p12 とプロファイルを置かずに済みます。ただし、そのためには **Admin のキー**が必要になります。漏れたときに公開まで行われてしまうので、この方針では使いません。

### Android

| 名前（例） | 中身 | 作る場所 | 権限・注意 |
| --- | --- | --- | --- |
| `ANDROID_UPLOAD_JKS_BASE64` | アップロード鍵（.jks） | `keytool` で作る | Play App Signing を使う（アプリの署名鍵は Google が持つ） |
| `ANDROID_KEY_PROPERTIES` | `key.properties` の中身（鍵のパスワード、別名、ファイルの場所） | 手で書く | `android/app/build.gradle.kts` の `signingConfigs` から読む |
| `PLAY_SERVICE_ACCOUNT_JSON` | Google Play Developer API を呼ぶサービスアカウントの鍵 | Google Cloud → サービスアカウント、Play Console → ユーザーと権限 | **そのアプリだけに、「テストトラックにアプリをリリース」の権限だけ**を与える |

**「テストトラックにアプリをリリース」の権限でできること**: 本番のトラック（`production`）には出せません。ただし、テストトラックには**内部テストだけでなく、クローズドテストと公開テスト（オープンテスト）も含まれます**。公開テストは、Google Play のストアの画面から誰でも参加して入れられるので、鍵が漏れると、**誰でも入れられるビルドを出される**おそれがあります。

- 公開テストのトラックは、使わないなら作りません（作ってある場合は止めておきます）。
- iOS の Developer の役割の API キーとは違い、Android では「利用者に届く物を出せない」とまでは鍵の権限で保証できません。漏れたときは、すぐに鍵を消し、テストトラックのリリースを確かめます（[8.](#8-鍵をなくしたとき漏れたとき)）。

サービスアカウントの JSON の鍵を置かずに、Workload Identity 連携（GitHub Actions が発行する一時的なトークンで認証する仕組み）を使うこともできます。その場合は、連携の条件に「このリポジトリの `main`」を指定します。

### Web（Firebase Hosting）

Web には審査がありません。自動で公開する場合も、モバイルと同じく **main からの手動のボタン（`workflow_dispatch`）**で公開します。タグをきっかけ（`on: push: tags`）にはしません。

- タグは、Write の権限がある人なら、**PR もレビューも通していないコミットにも付けてプッシュできます**。そのコミットに書き換えたワークフローを置いておけば、タグを付けるだけで、そのワークフローが本番の権限で動いてしまいます。
- Environment を `main` だけに限っていると、タグからの実行には鍵が渡りません。タグ（`v*`）を許可すると、上の穴が開きます。
- タグをきっかけにしたい場合は、タグのルールセットで `v*` を作れる人を限るなどの守りが別に要ります。この文書の方針では、そこまでせずに main からの手動に揃えます。

認証の決まりは次のとおりです。

- 認証には **Workload Identity 連携**を使い、**鍵のファイルは置きません**。
- 連携の条件に、リポジトリ名と `main`（`refs/heads/main`）に加えて、**公開に使うワークフローのファイル**を指定します。リポジトリ名と `main` だけだと、main にあるどのワークフローからでも公開の権限を取れてしまいます。条件の例（Google Cloud の Workload Identity プールのプロバイダの「属性条件」）:

  ```
  assertion.repository == '<持ち主>/<リポジトリ名>' &&
  assertion.ref == 'refs/heads/main' &&
  assertion.workflow_ref.startsWith('<持ち主>/<リポジトリ名>/.github/workflows/deploy-web.yml@')
  ```

  `workflow_ref` は、動いているワークフローのファイルを `<持ち主>/<リポジトリ名>/<ファイルの場所>@<ref>` の形で表す値です。`@` の後ろはブランチ名だけではなく ref 全体です（例: `<持ち主>/<リポジトリ名>/.github/workflows/deploy-web.yml@refs/heads/main`）。`@main` と書くと一致しません。
- 与える権限は、Firebase Hosting の公開に必要なものだけにします。プロジェクトの所有者・編集者の権限は与えません。

## 6. 誰が動かせるか

### GitHub の権限の決まり

| リポジトリでの役割 | 手動のボタン・`gh workflow run` | 設定（Environment・ルールセット）の変更 |
| --- | --- | --- |
| Read・Triage | 動かせない | できない |
| Write・Maintain | **動かせる** | できない |
| Admin | 動かせる | **できる** |

コードを書いてもらう人には Write が必要です。そのため、**役割だけでは「開発はできるが、アップロードはできない」を分けられません**。ワークフローごとに動かせる人を決める機能は、Environment の Required reviewers なら非公開リポジトリでは Enterprise のプランが必要で、独自の役割は公開・非公開に関係なく Enterprise が必要です（[9.](#9-プランによる違い)）。Team までのプランでは、次の 3 つを組み合わせて守ります。

### 1. 鍵は main だけで使える Environment に置く

[4.](#4-鍵の置き場所) の設定です。作業ブランチからボタンを押しても、作業ブランチに勝手なワークフローを書いても、鍵は渡りません。

### 2. ワークフローの中で、押した人を確かめる

[3. のワークフローの例](#ワークフローの例) の「実行してよい人か確かめる」のステップです。

- `github.triggering_actor` は、**ボタンを押した人（再実行した人を含む）**の GitHub のユーザー名です。
  `github.actor` は、再実行のときに最初に動かした人のままになることがあるので使いません。
- 一覧は main のワークフローの中身で判断されます。main は PR なしには変えられないので、一覧を書き換えるには PR を通す必要があります。
- **確認は、鍵を使うジョブごとに、最初のステップで行います**。確認を別のジョブにして `needs:` でつなぐと、許可された人の実行が成功したあとで、別の Write の人が鍵を使うジョブだけを再実行（Re-run job）したときに、確認のジョブは前の成功がそのまま使われ、確認を通らずに鍵が使われてしまいます。
- 再実行では、**元の実行のときのワークフロー（と一覧）**が使われます。一覧から人を外しても、その人は古い実行を再実行できてしまいます。人を外すときは、**一覧から外すのと一緒に、リポジトリの Write の権限も外します**。

### 3. すべての変更に、決めた人の承認を必須にする

鍵を使うジョブでは、ワークフローだけでなく、**リポジトリの中のビルドに関わるもの全部**が、鍵と同じマシンで動きます。例えば、`android/app/build.gradle.kts` に「`upload.jks` と `key.properties` を外へ送る」処理を足されると、次に許可された人がボタンを押したときに鍵が漏れます。`ios/Podfile`、`pubspec.yaml` と `pubspec.lock`（依存するパッケージのビルドの処理）、`Makefile`、`tool/` なども同じです。`.github/` だけを守っても足りません。

そこで、`.github/CODEOWNERS` に次のように書き、**リポジトリのすべてのファイル**を決めた人の承認の対象にします。

```
* @<GitHub のユーザー名>
```

さらに、main のルールセットの **Require a pull request before merging** で、次の 3 つを設定します。

| 設定 | 値 | 理由 |
| --- | --- | --- |
| Required approvals | 1 以上 | 承認がないとマージできないようにする |
| **Require review from Code Owners** | オン | その承認を、CODEOWNERS に書いた人のものに限る |
| **Dismiss stale pull request approvals when new commits are pushed** | オン | 承認のあとにコミットが足されたら、承認を取り消す。これがないと、無害な変更で承認をもらったあとに、鍵を外へ送る処理を足してマージできてしまう |

こうすると、他の人の PR は、確認の一覧の変更でもビルドの処理の変更でも、**決めた人が最後の中身を承認しない限りマージできません**。

一人で開発しているうちは、この設定を入れると**自分の PR を自分で承認できず、マージできなくなります**。人を招くときに入れます。

### Admin を渡す相手

Admin は、ルールセットを外す、Environment の設定や Secrets を変える、といった**守りそのものを変えられます**。Admin を渡すのは、鍵を任せられる人だけにします。

## 7. リリースの流れ

```
1. pubspec.yaml のバージョン名を 1.0.1 に上げる PR をマージする
2. 手動のボタンでテスト版をアップロードする         → TestFlight に 1.0.1 (1201)、内部テストに versionCode 1201
3. テストする。直すところがあれば、直して main にマージし、2. に戻る   → 1.0.1 (1301)
4. ストアの管理画面で、テストしたビルドを選んで審査に提出する（人が行う）
5. リジェクトされたら、直して main にマージ → 2. からやり直す   → 1.0.1 (1401) を提出し直す
6. 承認されたら公開する（人が行う）
7. 公開したビルドのコミットにタグを付け、GitHub の Releases を作る
```

- **リジェクトされたとき**: バージョン名は 1.0.1 のまま、ビルド番号だけ進めて出し直します。まだ公開していない版なら、同じバージョン名で何度でも提出し直せます。
- **審査に出すのは、テストしたビルドそのもの**です。App Store Connect では版の審査提出のときに TestFlight のビルドを選び、Play Console では内部テストのリリースを本番のトラックへ昇格させます。作り直さないので、テストした物と同じ物が出ます。
- **公開したあとの修正**は、次のバージョン名（1.0.2）で出します。
  - App Store は、公開した版より大きいバージョン名でないと、新しい版を作れません（ストアの決まり）。
  - Google Play が重複を見るのは `versionCode` だけで、バージョン名は同じでも出せます。それでも、利用者や問い合わせの対応で版を区別できるように、**公開するたびにバージョン名を上げ、iOS と Android で揃えます**（この文書の方針）。
- ストアで前の版に戻すことはできません（利用者の端末にはもう新しい版が入っているため）。戻したいときは、タグのコードから新しいバージョン名で作り直して出します。

### タグと Releases を付ける

公開したビルドのビルド番号（例: 1402）から、元の実行がわかります。下 2 桁が試行の回数、残りが実行番号（`OFFSET` を足した値）です。1402 なら、`OFFSET` が 0 のとき **14 番の実行の 2 回目**なので、Actions の画面でそのワークフローの 14 番の実行を開くと、元のコミットがわかります。

```bash
git tag v1.0.1 <そのコミットの SHA>
git push origin v1.0.1
gh release create v1.0.1 --title "1.0.1" --generate-notes
```

`--generate-notes` を付けると、前のタグからマージされた PR の一覧が、リリースノートとして自動で入ります。

## 8. 鍵をなくしたとき・漏れたとき

鍵の置き場所は、次の 2 か所だけです。

| 置き場所 | 用途 | 見られる人 |
| --- | --- | --- |
| GitHub の Environment secrets | CI が使う | 誰も読み出せない（ワークフローの中でだけ使える） |
| パスワード管理ツール（予備） | Secrets に登録し直すとき・なくしたときの備え | **鍵の管理者だけ** |

Secrets に登録した値は、あとから GitHub の画面で見ることができません。予備がないと、例えば Android のアップロード鍵は、Play Console に再設定を依頼するしかなくなります。そのため、書き出した元のファイルを予備として 1 部だけ保管します。開発者の Mac やリポジトリには置きません。

| 鍵 | なくしたとき | 漏れたとき |
| --- | --- | --- |
| iOS の配布用の証明書（.p12） | Apple Developer で新しく作り、プロファイルも作り直して、Secrets を入れ替える。公開中のアプリには影響しない | Apple Developer で**すぐ取り消し**、作り直す。取り消しても、公開中のアプリは使えたまま |
| iOS のプロビジョニングプロファイル | Apple Developer でもう一度ダウンロードするか、作り直す | 単体では署名できない（証明書の秘密鍵が要る）。証明書を取り消せば使えなくなる |
| App Store Connect の API キー（.p8） | 一度しかダウンロードできない。**取り消して、新しく発行**する | **すぐ取り消し**、新しく発行する。Developer の役割なら、公開まではされていない |
| Android のアップロード鍵（.jks） | Play App Signing を使っていれば、**Play Console からアップロード鍵の再設定を依頼**できる。アプリの署名鍵は Google が持っているので、アプリは出し続けられる | 同じく再設定を依頼する。認められるまでの間は、漏れた鍵でアップロードされ得るので、Play Console の権限やリリースを見張る |
| Google Play のサービスアカウントの鍵 | Google Cloud で新しい鍵を作り、古い鍵を消す | Google Cloud で**すぐ鍵を消す**。本番のトラックには出されていないが、テストトラック（公開テストを含む）のリリースを確かめ、身に覚えのないものは止める |

漏れたかもしれないときは、次のことを行います。

- 漏れた場所が Secrets・予備のパスワード管理ツール・ログなど、どこであっても、**鍵そのものを取り消して入れ替えます**（上の表）。Secrets と予備の両方を新しい鍵に置き換えます。
- Actions の実行の記録と、ストアの管理画面の操作の記録（アップロードされたビルド、テストトラックのリリース）を確かめます。
- 予備から漏れたおそれがあるときは、パスワード管理ツールを開ける人と、その人のアカウントの守り（2 段階認証など）も見直します。

## 9. プランによる違い

非公開リポジトリで使える機能は、プランによって違います。公開リポジトリなら、**独自のリポジトリの役割を除いて** Free で使えます（独自のリポジトリの役割は、公開・非公開に関係なく Enterprise が必要です）。

| 機能 | Free | Pro（個人） | Team（組織） | Enterprise |
| --- | --- | --- | --- | --- |
| ルールセット・ブランチの保護 | 使えない | 使える | 使える | 使える |
| Environment・Environment secrets | 使えない | 使える | 使える | 使える |
| Deployment branches and tags（`main` だけに限る） | 使えない | 使える | 使える | 使える |
| Required reviewers（デプロイのたびに承認を待つ）・Wait timer | 使えない | 使えない | **使えない** | 使える |
| 独自のリポジトリの役割 | 使えない | 使えない | 使えない | 使える |

- この文書の方針（Environment secrets を main だけで使い、ジョブごとの確認と CODEOWNERS で動かせる人を限る）は、**Team プランで実現できる範囲**で組み立てています。
- 一人で開発するなら、個人のアカウントの Pro でも上の表の機能は使えます。複数の人で開発し、メンバーやチームごとに権限を管理するなら、組織（Team）に置きます。
- 料金や使える機能は変わることがあるので、設定する前に GitHub のドキュメントで確かめてください。
