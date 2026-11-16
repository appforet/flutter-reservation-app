# リリースと鍵の管理の方針

> **このプロジェクトでは実施していません。**
> このアプリはストアに出さず、TestFlight などでの配布もしません。CI からの自動デプロイも作りません（仕様書 #1 の技術的な決定 35・36）。
> Web 版の公開（`firebase deploy`）は、開発者が手元で手動で行います。
> この文書は、**実際の案件でモバイルアプリ（iOS / Android）と Web を出すなら、どう進めて、鍵をどう管理するか**の設計です。他のプロジェクトにもそのまま使えるように、このプロジェクトに固有の値はできるだけ入れていません。

## 1. 前提と方針

- **main にマージしても、デプロイはしない。** main へのマージで動くのは、検査（[CI](../.github/workflows/ci.yml)）だけ。
- **テスト版のアップロードは手動で行う。** GitHub Actions の手動のボタン（`workflow_dispatch`）から、TestFlight と Google Play の内部テストへ上げる。モバイルアプリのテスト版は毎日出すものではないので、マージのたびに自動で上げることはしない。
- **本番の公開は人が行う。** 審査への提出と公開は、App Store Connect と Google Play Console の画面から人が行う。CI に渡す鍵には、公開できる権限を持たせない（[5. 必要な鍵](#5-必要な鍵の一覧)）。
- **鍵は GitHub の Environment secrets にまとめて置く。** 開発者の手元には、配布用の鍵を置かない。ビルドと署名は CI だけで行う。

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
| `+5` | ビルド番号（iOS: `CFBundleVersion`、Android: `versionCode`） | ストアが内部で使う通し番号 | **アップロードのたびに増やす** |

- ストアは、**同じビルド番号の二度目のアップロードを受け付けません**。同じバージョン名のまま、ビルド番号だけ違うものは何個でも上げられます。
- ビルド番号は、CI の実行番号 `github.run_number` を使います。`flutter build ... --build-number=${{ github.run_number }}` と渡すと、`pubspec.yaml` の `+` 以降は上書きされます。そのため、ビルド番号のためにファイルを書き換えてコミットする必要はありません。
- `github.run_number` は、ワークフローごとに 1 から数えます。ワークフローのファイル名を変えると 1 に戻るので、そのときは `${{ github.run_number + 100 }}` のように、それまでの番号より大きくなるよう底上げします。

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

jobs:
  # ボタンを押した人が、決めた人かどうかを確かめる。
  # この一覧は main のワークフローの中身で判断されるので、他の人が PR なしに書き換えることはできない（6. を参照）。
  guard:
    runs-on: ubuntu-latest
    steps:
      - name: 実行してよい人か確かめる
        env:
          ALLOWED: '["<GitHub のユーザー名>"]'
          ACTOR: ${{ github.triggering_actor }}
        run: |
          if ! echo "$ALLOWED" | jq -e --arg a "$ACTOR" 'index($a)' > /dev/null; then
            echo "::error::$ACTOR はテスト版をアップロードできません"
            exit 1
          fi

  ios:
    needs: guard
    if: ${{ inputs.platform != 'android' }}
    runs-on: macos-latest       # Xcode が入っている。1 分を 10 分として数える
    environment: production     # 鍵はこの環境にだけ置く。main 以外からは渡らない
    timeout-minutes: 60
    steps:
      - uses: actions/checkout@v7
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
            --build-number=${{ github.run_number }} \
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
    needs: guard
    if: ${{ inputs.platform != 'ios' }}
    runs-on: ubuntu-latest      # Android SDK が入っている。1 分は 1 分として数える
    environment: production
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@v7
      - uses: actions/setup-java@v5
        with:
          distribution: temurin
          java-version: '17'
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
        run: flutter build appbundle --release --build-number=${{ github.run_number }}

      # Google Play の内部テストへ上げる。外部のアクションはコミットの SHA で固定する。
      # （例: r0adkll/upload-google-play。track: internal。サービスアカウントの JSON を渡す）
```

- `secrets.*` の名前は例です。登録していない名前を読むとエラーにならず空の文字列になるので、登録した名前と一致させます。
- 外部のアクションは、CI と同じくコミットの SHA で固定します（タグの付け替えで中身が変わるのを防ぐため）。
- Google Play では、**最初の 1 回は Play Console の画面から手でアップロード**する必要があります。API からのアップロードは、アプリが登録されたあとから使えます。

### 鍵を渡すジョブで使う外部のアクション

外部のアクションは、そのジョブに渡された Secrets を読めます。作者のアカウントが乗っ取られて中身を書き換えられると、鍵を盗まれます（2025 年 3 月の `tj-actions/changed-files` では、タグが悪意のあるコミットに付け替えられ、多くのリポジトリで Secrets がログに書き出されました）。SHA で固定していれば付け替えの影響は受けませんが、**鍵を渡すジョブでは、外部のアクションそのものをできるだけ減らします**。

| ジョブ | Flutter の入れ方 | 理由 |
| --- | --- | --- |
| CI（[ci.yml](../.github/workflows/ci.yml)。鍵なし） | `subosito/flutter-action` を SHA で固定して使う | キャッシュがあり速い。`permissions: contents: read` で Secrets も渡していないので、取られて困るものがほとんどない |
| テスト版のアップロード（鍵あり） | **Flutter の公式のリポジトリから直接入れる** | 外部のアクションに頼らない。キャッシュがない分、毎回 1〜2 分ほど遅くなる |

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

サービスアカウントの JSON の鍵を置かずに、Workload Identity 連携（GitHub Actions が発行する一時的なトークンで認証する仕組み）を使うこともできます。その場合は、連携の条件に「このリポジトリの `main`」を指定します。

### Web（Firebase Hosting）

Web は審査がないので、自動で公開するならタグをきっかけにします（`on: push: tags: ['v*']`）。

- 認証には **Workload Identity 連携**を使い、**鍵のファイルは置きません**。
- 連携の条件に、リポジトリ名と `main`（タグで公開するなら、そのタグ）を指定します。
- 与える権限は、Firebase Hosting の公開に必要なものだけにします。プロジェクトの所有者・編集者の権限は与えません。

## 6. 誰が動かせるか

### GitHub の権限の決まり

| リポジトリでの役割 | 手動のボタン・`gh workflow run` | 設定（Environment・ルールセット）の変更 |
| --- | --- | --- |
| Read・Triage | 動かせない | できない |
| Write・Maintain | **動かせる** | できない |
| Admin | 動かせる | **できる** |

コードを書いてもらう人には Write が必要です。そのため、**役割だけでは「開発はできるが、アップロードはできない」を分けられません**。ワークフローごとに動かせる人を決める機能（独自の役割、Environment の Required reviewers）は、非公開リポジトリでは Enterprise のプランが必要です（[9.](#9-プランによる違い)）。Team までのプランでは、次の 3 つを組み合わせて守ります。

### 1. 鍵は main だけで使える Environment に置く

[4.](#4-鍵の置き場所) の設定です。作業ブランチからボタンを押しても、作業ブランチに勝手なワークフローを書いても、鍵は渡りません。

### 2. ワークフローの中で、押した人を確かめる

[3. のワークフローの例](#ワークフローの例) の `guard` ジョブです。

- `github.triggering_actor` は、**ボタンを押した人（再実行した人を含む）**の GitHub のユーザー名です。
  `github.actor` は、再実行のときに最初に動かした人のままになることがあるので使いません。
- 一覧は main のワークフローの中身で判断されます。main は PR なしには変えられないので、一覧を書き換えるには PR を通す必要があります。

### 3. `.github/` の変更には、決めた人の承認を必須にする

`.github/CODEOWNERS` に次のように書きます。

```
/.github/ @<GitHub のユーザー名>
```

さらに、main のルールセットで **Require a pull request before merging** の承認数を 1 以上にし、**Require review from Code Owners** をオンにします。こうすると、他の人が PR で `guard` の一覧に自分を足しても、**決めた人が承認しない限りマージできません**。

一人で開発しているうちは、この設定を入れると**自分の PR を自分で承認できず、マージできなくなります**。人を招くときに入れます。

### Admin を渡す相手

Admin は、ルールセットを外す、Environment の設定や Secrets を変える、といった**守りそのものを変えられます**。Admin を渡すのは、鍵を任せられる人だけにします。

## 7. リリースの流れ

```
1. pubspec.yaml のバージョン名を 1.0.1 に上げる PR をマージする
2. 手動のボタンでテスト版をアップロードする         → TestFlight に 1.0.1 (12)、内部テストに versionCode 12
3. テストする。直すところがあれば、直して main にマージし、2. に戻る   → 1.0.1 (13)
4. ストアの管理画面で、テストしたビルドを選んで審査に提出する（人が行う）
5. リジェクトされたら、直して main にマージ → 2. からやり直す   → 1.0.1 (14) を提出し直す
6. 承認されたら公開する（人が行う）
7. 公開したビルドのコミットにタグを付け、GitHub の Releases を作る
```

- **リジェクトされたとき**: バージョン名は 1.0.1 のまま、ビルド番号だけ進めて出し直します。まだ公開していない版なら、同じバージョン名で何度でも提出し直せます。
- **審査に出すのは、テストしたビルドそのもの**です。App Store Connect では版の審査提出のときに TestFlight のビルドを選び、Play Console では内部テストのリリースを本番のトラックへ昇格させます。作り直さないので、テストした物と同じ物が出ます。
- **公開したあとの修正**は、次のバージョン名（1.0.2）で出します。一度公開したバージョン名は、もう使えません。
- ストアで前の版に戻すことはできません（利用者の端末にはもう新しい版が入っているため）。戻したいときは、タグのコードから新しいバージョン名で作り直して出します。

### タグと Releases を付ける

公開したビルドのビルド番号（例: 14）は、CI の実行番号です。Actions の画面でそのワークフローの 14 番の実行を開くと、元のコミットがわかります。

```bash
git tag v1.0.1 <そのコミットの SHA>
git push origin v1.0.1
gh release create v1.0.1 --title "1.0.1" --generate-notes
```

`--generate-notes` を付けると、前のタグからマージされた PR の一覧が、リリースノートとして自動で入ります。

## 8. 鍵をなくしたとき・漏れたとき

鍵は GitHub の Secrets にしか置かないので、**書き出した元のファイルは、パスワード管理ツールなど安全な場所に 1 部だけ保管**しておきます。Secrets に登録した値は、あとから GitHub の画面で見ることができないためです。

| 鍵 | なくしたとき | 漏れたとき |
| --- | --- | --- |
| iOS の配布用の証明書（.p12） | Apple Developer で新しく作り、プロファイルも作り直して、Secrets を入れ替える。公開中のアプリには影響しない | Apple Developer で**すぐ取り消し**、作り直す。取り消しても、公開中のアプリは使えたまま |
| iOS のプロビジョニングプロファイル | Apple Developer でもう一度ダウンロードするか、作り直す | 単体では署名できない（証明書の秘密鍵が要る）。証明書を取り消せば使えなくなる |
| App Store Connect の API キー（.p8） | 一度しかダウンロードできない。**取り消して、新しく発行**する | **すぐ取り消し**、新しく発行する。Developer の役割なら、公開まではされていない |
| Android のアップロード鍵（.jks） | Play App Signing を使っていれば、**Play Console からアップロード鍵の再設定を依頼**できる。アプリの署名鍵は Google が持っているので、アプリは出し続けられる | 同じく再設定を依頼する。認められるまでの間は、漏れた鍵でアップロードされ得るので、Play Console の権限やリリースを見張る |
| Google Play のサービスアカウントの鍵 | Google Cloud で新しい鍵を作り、古い鍵を消す | Google Cloud で**すぐ鍵を消す**。テストトラックの権限だけなら、本番には出されていない |

漏れたかもしれないときは、鍵を入れ替えたうえで、Actions の実行の記録と、ストアの管理画面の操作の記録（アップロードされたビルド）を確かめます。

## 9. プランによる違い

非公開リポジトリで使える機能は、プランによって違います（公開リポジトリなら、どれも Free で使えます）。

| 機能 | Free | Pro（個人） | Team（組織） | Enterprise |
| --- | --- | --- | --- | --- |
| ルールセット・ブランチの保護 | 使えない | 使える | 使える | 使える |
| Environment・Environment secrets | 使えない | 使える | 使える | 使える |
| Deployment branches and tags（`main` だけに限る） | 使えない | 使える | 使える | 使える |
| Required reviewers（デプロイのたびに承認を待つ）・Wait timer | 使えない | 使えない | **使えない** | 使える |
| 独自のリポジトリの役割 | 使えない | 使えない | 使えない | 使える |

- この文書の方針（Environment secrets を main だけで使い、`guard` と CODEOWNERS で動かせる人を限る）は、**Team プランで実現できる範囲**で組み立てています。
- 一人で開発するなら、個人のアカウントの Pro でも上の表の機能は使えます。複数の人で開発し、メンバーやチームごとに権限を管理するなら、組織（Team）に置きます。
- 料金や使える機能は変わることがあるので、設定する前に GitHub のドキュメントで確かめてください。
