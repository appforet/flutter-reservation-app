# リリースと鍵の管理の方針

> **このプロジェクトでは実施していません。** ストアに出さず、TestFlight などでの配布もせず、CI からの自動デプロイもしません（#1 の技術的な決定 35・36）。Web 版の公開は手元で手動で行います（[operations.md](operations.md#2-web-版とセキュリティルールを公開する)）。
>
> この文書は、**実際の案件でモバイルアプリ（iOS / Android）と Web を出すなら、どう進め、鍵をどう管理するか**の設計です。ほかのプロジェクトにも使えるよう、このプロジェクトに固有の値はできるだけ入れていません。

## 1. 前提と方針

- **main にマージしても、デプロイはしない。** main へのマージで動くのは検査（[CI](../../.github/workflows/ci.yml)）だけ。
- **テスト版は手動で上げる。** GitHub Actions の手動のボタン（`workflow_dispatch`）で、TestFlight と Google Play の内部テストへ上げる。テスト版は毎日出すものではないので、マージのたびには上げない。
- **本番の公開は人が行う。** 審査への提出と公開は、ストアの管理画面から人が行う。CI の鍵には、本番に出す権限を持たせない（[5.](#5-必要な鍵の一覧)）。
- **CI の鍵は、GitHub の Environment secrets にだけ置く。** 開発者の Mac やリポジトリには置かず、ビルドと署名は CI だけで行う。Secrets はあとから読み出せないので、元のファイルは、鍵の管理者だけが開けるパスワード管理ツールに 1 部だけ保管する（[8.](#8-鍵をなくしたとき漏れたとき)）。

| 操作 | 誰が・何が | きっかけ |
| --- | --- | --- |
| 検査（解析・テスト・Web のビルド） | CI | PR・main へのマージ |
| テスト版のアップロード | CI | 決めた人が手動のボタンを押す |
| 審査への提出・本番の公開 | 人（ストアの管理画面） | 人が決める |
| タグと GitHub の Releases | 人 | 公開したあと |

## 2. ブランチとタグ

### ブランチは GitHub Flow

ブランチは **main と作業ブランチの 2 種類だけ**です。develop のような中間のブランチは作りません。

1. main から作業ブランチを作る（例: `feat/12-menu-edit`）
2. PR を出し、CI とレビューを通す
3. main にスカッシュマージし、作業ブランチを消す
4. **main はいつでも出せる状態**に保つ

いつ出すかは、ブランチではなく、手動のボタンと人の判断で決めます。

### タグは公開した版にだけ、あとから付ける

- タグ（`v1.0.1` など）は、**ストアで公開した版のコミットにだけ**付けます。審査に出す時点では付けません。リジェクトされると、公開されなかったビルドを指すタグが残るためです。
- タグはデプロイのきっかけにしません（`on: push: tags` を書かない）。**公開中の版のコードがどれかを残すための記録**です。
- 一度付けたタグは付け直さず、直すときは番号を進めます。

### バージョン名とビルド番号

`pubspec.yaml` の `version: 1.0.1+5` に、2 つの番号があります。

| 部分 | 名前 | 意味 | 変えるとき |
| --- | --- | --- | --- |
| `1.0.1` | バージョン名（iOS: `CFBundleShortVersionString`、Android: `versionName`） | 利用者に見える番号 | 公開する版ごとに 1 回。PR で書き換える |
| `+5` | ビルド番号（iOS: `CFBundleVersion`、Android: `versionCode`） | ストアが内部で使う番号 | **アップロードのたび** |

- ストアは**同じビルド番号を二度受け付けません**（Google Play は、前より大きい `versionCode` だけ）。同じバージョン名で、ビルド番号だけ違うものは何個でも上げられます。
- ビルド番号は CI の実行番号から作り、`flutter build ... --build-number="$BUILD_NUMBER"` で渡します。`pubspec.yaml` の `+` 以降は上書きされるので、書き換えてコミットする必要はありません。

```
ビルド番号 = (github.run_number + OFFSET) × 100 + github.run_attempt
```

| 部分 | 意味 | なぜ使うか |
| --- | --- | --- |
| `github.run_number` | ワークフローの何番目の実行か | 新しく実行するたびに 1 増える |
| `github.run_attempt` | その実行の何回目の試行か | **再実行では `run_number` が変わらない。** iOS が成功して Android が失敗したあとに「Re-run all jobs」を押すと、iOS が同じ番号でもう一度送られて拒否される。試行の回数を足せば番号が変わる |
| `OFFSET` | 底上げの値（初めは 0） | ワークフローのファイル名を変えると `run_number` が 1 に戻る。そのとき、それまでより大きくなるよう増やす |

例えば 14 番の実行の 1 回目は `1401`、再実行の 2 回目は `1402` です。番号から元の実行をたどれます（[7.](#タグと-releases-を付ける)）。GitHub Actions の式（`${{ }}`）では足し算ができないので、計算はシェルの `$(( ))` で行います。

## 3. テスト版のアップロード

### 動かし方

- 画面から: Actions → 「テスト版をアップロード」→ **Run workflow** → ブランチは `main`、アップロード先を選ぶ
- コマンドから: `gh workflow run upload-test.yml --ref main -f platform=both`

手動のボタンは、ワークフローのファイルが **main（既定のブランチ）にあるとき**だけ出ます。

### ワークフローの例

`.github/workflows/upload-test.yml` の骨組みです。考え方を示すもので、このままでは動きません。

```yaml
name: テスト版をアップロード

on:
  workflow_dispatch:
    inputs:
      platform:
        type: choice
        options: [both, ios, android]
        default: both

permissions:
  contents: read

env:
  # アップロードしてよい人。main の中身で判断されるので、PR なしには書き換えられない（6.）
  ALLOWED_ACTORS: '["<GitHub のユーザー名>"]'
  # ワークフローのファイル名を変えたときに増やす（2.）
  BUILD_NUMBER_OFFSET: 0

jobs:
  ios:
    if: ${{ inputs.platform != 'android' }}
    runs-on: macos-latest       # 1 分を 10 分として数える
    environment: production     # 鍵はこの環境にだけ置く。main 以外には渡らない
    timeout-minutes: 60
    steps:
      # 鍵を使うジョブごとに、最初のステップで確かめる（別のジョブにすると再実行で飛ばされる。6.）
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

      # 鍵を渡すジョブでは、GitHub 社のアクションも SHA で固定する（下の「外部のアクション」）
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false   # GitHub のトークンを .git/config に残さない
      # （Flutter を公式のリポジトリから入れる。下の「外部のアクション」）
      # 一時的なキーチェーンに .p12 とプロファイルを入れる。ジョブが終わればマシンごと消える。
      # Secrets は、それを使うステップの env: にだけ渡す（鍵に触れる範囲を狭める）
      - name: 署名の準備
        env:
          IOS_DIST_P12_BASE64: ${{ secrets.IOS_DIST_P12_BASE64 }}
          IOS_DIST_P12_PASSWORD: ${{ secrets.IOS_DIST_P12_PASSWORD }}
          IOS_PROFILE_BASE64: ${{ secrets.IOS_PROFILE_BASE64 }}
        run: |
          # security create-keychain / security import / プロファイルを置く、など
      - run: flutter build ipa --release --build-number="$BUILD_NUMBER" --export-options-plist=ios/ExportOptions.plist
      # （App Store Connect の API キー（Developer の役割）で、xcrun altool で TestFlight へ上げる）

  android:
    if: ${{ inputs.platform != 'ios' }}
    runs-on: ubuntu-latest
    environment: production
    timeout-minutes: 30
    steps:
      # （「実行してよい人か確かめる」「ビルド番号を決める」「checkout」は ios と同じ）
      - name: JDK 17 を使う（外部のアクションを使わず、マシンに入っているもの）
        run: echo "JAVA_HOME=$JAVA_HOME_17_X64" >> "$GITHUB_ENV"
      # （Flutter を入れる。ios と同じ）
      # （アップロード鍵 .jks と android/key.properties を Secrets から作る。リポジトリには含めない）
      - run: flutter build appbundle --release --build-number="$BUILD_NUMBER"
      # （Google Play の内部テストへ上げる。外部のアクションを使うなら SHA で固定する）
```

- `secrets.*` の名前を間違えると、エラーにならず空の文字列になります。登録した名前と一致させます。
- 失敗したら、再実行しても新しく実行してもかまいません。試行の回数が番号に入るので、重なりません。片方だけ出し直すなら、新しく実行してそのプラットフォームを選ぶ方が分かりやすいです。
- Google Play は、**最初の 1 回は Play Console から手でアップロード**します。API は、アプリが登録されたあとから使えます。

### 外部のアクション

外部のアクションは、ジョブに渡された Secrets を読めます。作者のアカウントが乗っ取られると、鍵を盗まれます（2025 年 3 月の `tj-actions/changed-files` では、タグが悪意のあるコミットに付け替えられ、多くのリポジトリで Secrets がログに出ました）。**鍵を渡すジョブでは、外部のアクションをできるだけ減らし、残すものは GitHub 社のものも SHA で固定します。** SHA の更新は Dependabot に任せ、PR で中身を確かめてからマージします。

| ジョブ | アクションの使い方 | 理由 |
| --- | --- | --- |
| CI（鍵なし） | `subosito/flutter-action` を SHA で固定（[setup-flutter/action.yml](../../.github/actions/setup-flutter/action.yml) の 1 か所）。GitHub 社のものはタグで指定 | キャッシュがあり速い。Secrets を渡していないので、取られて困るものがほとんどない |
| テスト版のアップロード（鍵あり） | `actions/checkout` だけを SHA で固定。Flutter は公式のリポジトリから、JDK はマシンのものを使う | 鍵のそばで動く外部のコードを減らす。キャッシュがない分、1〜2 分遅くなる |

Flutter を入れる公式のアクションはありません（`subosito/flutter-action` は個人のもの、`dart-lang/setup-dart` は Flutter を入れない）。公式のリポジトリから入れるには、次のように書きます。

```yaml
      - name: Flutter を入れる（.fvmrc の版）
        run: |
          version="$(jq -er '.flutter' .fvmrc)"
          git clone --depth 1 --branch "$version" https://github.com/flutter/flutter.git "$HOME/flutter"
          echo "$HOME/flutter/bin" >> "$GITHUB_PATH"
      - run: flutter --version   # $GITHUB_PATH は次のステップから効く
```

Google Play へのアップロードに外部のアクション（`r0adkll/upload-google-play` など）を使うときも、SHA で固定し、その時点のコードを読んでから使います。避けたいときは、Google の公式のライブラリで Google Play Developer API を呼ぶ小さなスクリプトを書きます。

## 4. 鍵の置き場所

| | Repository secrets | Environment secrets |
| --- | --- | --- |
| 設定する場所 | Settings → Secrets and variables → Actions | Settings → Environments → `production` |
| 渡されるジョブ | すべてのワークフローのすべてのジョブ | `environment: production` と書いたジョブだけ |
| 使えるブランチを限れるか | 限れない | 限れる（Deployment branches and tags） |

**ストアの鍵は Environment secrets にだけ置きます。**

- Repository secrets は**どのブランチのワークフローにも渡ります**。Write の人が、作業ブランチに「Secrets を外へ送る」ワークフローを書いてプッシュするだけで、鍵を取り出せます。
- Environment secrets を `main` だけに限れば、**作業ブランチのワークフローには渡りません**。main はルールセット（PR と CI が必須）で守るので、勝手には書き換えられません。

設定の手順:

1. Settings → Environments → **New environment** → `production`
2. **Deployment branches and tags** を **Selected branches and tags** にし、`main` を足す
3. **Environment secrets** に、[5.](#5-必要な鍵の一覧) の鍵を登録する。ファイル（.p12・.jks・.p8・プロファイル）は `base64 -i dist.p12 | pbcopy` のように文字列にしてから
4. Repository secrets に、ストアの鍵が残っていないことを確かめる

## 5. 必要な鍵の一覧

### iOS

| 名前（例） | 中身 | 作る場所 | 注意 |
| --- | --- | --- | --- |
| `IOS_DIST_P12_BASE64`・`IOS_DIST_P12_PASSWORD` | 配布用の証明書（Apple Distribution）と秘密鍵（.p12）とパスワード | Apple Developer → Certificates | チームで作れる数に上限がある |
| `IOS_PROFILE_BASE64` | App Store 配布用のプロビジョニングプロファイル | Apple Developer → Profiles | 証明書を作り直したら作り直す |
| `ASC_KEY_ID`・`ASC_ISSUER_ID`・`ASC_KEY_P8_BASE64` | App Store Connect の API キー | App Store Connect → ユーザとアクセス → 統合 | **役割は Developer** |

**API キーを Developer にする理由**: Developer は TestFlight に上げられますが、**審査への提出と公開はできません**。「公開は人が行う」を、運用の決まりだけでなく**鍵の権限で保証**できます。

| 操作 | Developer | App Manager | Admin |
| --- | --- | --- | --- |
| TestFlight へのアップロード | できる | できる | できる |
| 審査への提出・公開 | **できない** | できる | できる |
| 証明書の作成・取り消し | できない | できない | できる |

Xcode のクラウド署名を使えば .p12 とプロファイルは要りませんが、**Admin のキー**が要ります。漏れると公開までされるので使いません。

### Android

| 名前（例） | 中身 | 作る場所 | 注意 |
| --- | --- | --- | --- |
| `ANDROID_UPLOAD_JKS_BASE64` | アップロード鍵（.jks） | `keytool` | Play App Signing を使う（アプリの署名鍵は Google が持つ） |
| `ANDROID_KEY_PROPERTIES` | `key.properties`（パスワード・別名・場所） | 手で書く | `build.gradle.kts` の `signingConfigs` から読む |
| `PLAY_SERVICE_ACCOUNT_JSON` | Google Play Developer API のサービスアカウントの鍵 | Google Cloud・Play Console | **そのアプリだけに「テストトラックにアプリをリリース」だけ**を与える |

この権限では本番のトラックには出せません。ただし、テストトラックには**クローズドテストと公開テストも含まれます**。公開テストは誰でも参加できるので、鍵が漏れると**誰でも入れられるビルドを出される**おそれがあります。

- 公開テストのトラックは、使わないなら作りません（あるなら止めておきます）。
- iOS と違い、Android では「利用者に届く物を出せない」とまでは鍵の権限で保証できません。漏れたら、すぐ鍵を消し、テストトラックを確かめます（[8.](#8-鍵をなくしたとき漏れたとき)）。

JSON の鍵の代わりに、Workload Identity 連携（GitHub Actions の一時的なトークンで認証）も使えます。そのときは連携の条件に「このリポジトリの `main`」を指定します。

### Web（Firebase Hosting）

Web には審査がありません。自動で公開する場合も、**main からの手動のボタン**で公開し、タグをきっかけにはしません。

- タグは、Write の人なら**PR もレビューも通していないコミットにも付けられます**。そこに書き換えたワークフローを置けば、タグを付けるだけで本番の権限で動いてしまいます。
- Environment を `main` だけに限っていれば、タグからの実行には鍵が渡りません。タグ（`v*`）を許可すると、この穴が開きます。
- タグをきっかけにするなら、タグのルールセットで `v*` を作れる人を限るなどの守りが別に要ります。この方針では、main からの手動にそろえます。

認証は **Workload Identity 連携**で、**鍵のファイルは置きません**。連携の条件（プロバイダーの属性条件）には、リポジトリと `main` に加えて、**公開に使うワークフローのファイル**も指定します。リポジトリと `main` だけだと、main のどのワークフローからでも公開の権限を取れてしまいます。

```
assertion.repository == '<持ち主>/<リポジトリ名>' &&
assertion.ref == 'refs/heads/main' &&
assertion.workflow_ref.startsWith('<持ち主>/<リポジトリ名>/.github/workflows/deploy-web.yml@')
```

- `workflow_ref` の `@` の後ろは、ブランチ名ではなく ref 全体（`@refs/heads/main`）です。`@main` では一致しません。
- 与える権限は、Firebase Hosting の公開に要るものだけにします。所有者・編集者の権限は与えません。

## 6. 誰が動かせるか

| リポジトリでの役割 | 手動のボタン・`gh workflow run` | 設定（Environment・ルールセット）の変更 |
| --- | --- | --- |
| Read・Triage | 動かせない | できない |
| Write・Maintain | **動かせる** | できない |
| Admin | 動かせる | **できる** |

コードを書く人には Write が要るので、**役割だけでは「開発はできるが、アップロードはできない」を分けられません**。ワークフローごとに動かせる人を決める機能のうち、Environment の Required reviewers は、非公開リポジトリでは Enterprise が要ります。独自の役割は、公開・非公開に関係なく Enterprise が要ります（[9.](#9-プランによる違い)）。Team までのプランでは、次の 3 つを組み合わせて守ります。

### 1. 鍵は main だけで使える Environment に置く

[4.](#4-鍵の置き場所) の設定です。作業ブランチからボタンを押しても、作業ブランチに勝手なワークフローを書いても、鍵は渡りません。

### 2. ワークフローの中で、押した人を確かめる

[ワークフローの例](#ワークフローの例) の「実行してよい人か確かめる」のステップです。

- `github.triggering_actor`（**ボタンを押した人。再実行した人を含む**）で確かめます。`github.actor` は、再実行のときに最初の人のままになることがあるので使いません。
- 一覧は main のワークフローの中身で判断されるので、書き換えるには PR が要ります。
- **確認は、鍵を使うジョブごとに、最初のステップで行います。** 別のジョブにして `needs:` でつなぐと、許可された人の実行が成功したあと、別の Write の人が鍵のジョブだけを再実行したときに、確認のジョブは前の成功が使われ、確認を通らずに鍵が使われます。
- 再実行では、**元の実行のときのワークフロー（と一覧）**が使われます。一覧から外した人も、古い実行を再実行できてしまうので、**一覧から外すときは Write の権限も外します**。

### 3. すべての変更に、決めた人の承認を必須にする

鍵を使うジョブでは、**ビルドに関わるもの全部**が鍵と同じマシンで動きます。例えば `build.gradle.kts` に「鍵を外へ送る」処理を足されると、次に許可された人がボタンを押したときに漏れます。`ios/Podfile`・`pubspec.yaml` と `pubspec.lock`（依存するパッケージのビルドの処理）・`Makefile`・`tool/` も同じで、`.github/` だけを守っても足りません。

そこで、`.github/CODEOWNERS` に `* @<GitHub のユーザー名>` と書いて**すべてのファイル**を承認の対象にし、main のルールセットの **Require a pull request before merging** で次を設定します。

| 設定 | 値 | 理由 |
| --- | --- | --- |
| Required approvals | 1 以上 | 承認がないとマージできないようにする |
| **Require review from Code Owners** | オン | 承認を、CODEOWNERS の人のものに限る |
| **Dismiss stale pull request approvals when new commits are pushed** | オン | 承認のあとにコミットが足されたら取り消す。ないと、無害な変更で承認をもらってから、鍵を送る処理を足してマージできる |

これで、ほかの人の PR は、**決めた人が最後の中身を承認しない限りマージできません**。一人で開発しているうちは、自分の PR を承認できずマージできなくなるので、人を招くときに入れます。

### Admin を渡す相手

Admin は、ルールセットや Environment・Secrets といった**守りそのものを変えられます**。鍵を任せられる人だけに渡します。

## 7. リリースの流れ

```
1. pubspec.yaml のバージョン名を 1.0.1 に上げる PR をマージする
2. 手動のボタンでテスト版を上げる                    → 1.0.1 (1201)
3. テストする。直すところがあれば、直して main にマージし、2. へ → 1.0.1 (1301)
4. ストアの管理画面で、テストしたビルドを審査に出す（人）
5. リジェクトされたら、直して main にマージ → 2. から    → 1.0.1 (1401) を出し直す
6. 承認されたら公開する（人）
7. 公開したビルドのコミットにタグを付け、Releases を作る
```

- **リジェクトされたら**、バージョン名はそのままで、ビルド番号だけ進めて出し直します。まだ公開していない版なら、同じバージョン名で何度でも出し直せます。
- **審査に出すのは、テストしたビルドそのもの**です。App Store Connect では TestFlight のビルドを選び、Play Console では内部テストのリリースを本番へ昇格させます。作り直さないので、テストした物と同じ物が出ます。
- **公開したあとの修正**は、次のバージョン名（1.0.2）で出します。App Store は、公開した版より大きいバージョン名でないと新しい版を作れません（ストアの決まり）。Google Play はバージョン名が同じでも出せますが、利用者や問い合わせの対応で版を区別できるよう、**公開のたびに上げ、iOS と Android でそろえます**（この文書の方針）。
- ストアで前の版には戻せません。戻したいときは、タグのコードから新しいバージョン名で作り直します。

### タグと Releases を付ける

ビルド番号（例: 1402）の下 2 桁が試行の回数、残りが実行番号（`OFFSET` を足した値）です。1402 なら（`OFFSET` が 0 のとき）**14 番の実行の 2 回目**なので、Actions でその実行を開けば元のコミットが分かります。

```bash
git tag v1.0.1 <そのコミットの SHA>
git push origin v1.0.1
gh release create v1.0.1 --title "1.0.1" --generate-notes   # 前のタグからの PR の一覧がノートに入る
```

## 8. 鍵をなくしたとき・漏れたとき

| 置き場所 | 用途 | 見られる人 |
| --- | --- | --- |
| GitHub の Environment secrets | CI が使う | 誰も読み出せない（ワークフローの中でだけ使える） |
| パスワード管理ツール（予備） | 登録し直すとき・なくしたときの備え | **鍵の管理者だけ** |

予備がないと、例えば Android のアップロード鍵は、Play Console に再設定を頼むしかなくなります。開発者の Mac やリポジトリには置きません。

| 鍵 | なくしたとき | 漏れたとき |
| --- | --- | --- |
| iOS の証明書（.p12） | 作り直し、プロファイルも作り直して、Secrets を入れ替える | **すぐ取り消し**、作り直す。公開中のアプリは使えたまま |
| iOS のプロファイル | ダウンロードし直すか、作り直す | 単体では署名できない。証明書を取り消せば使えなくなる |
| App Store Connect の API キー（.p8） | 一度しかダウンロードできないので、取り消して新しく発行する | **すぐ取り消し**、発行し直す。Developer なら公開まではされていない |
| Android のアップロード鍵（.jks） | Play App Signing なら、**Play Console に再設定を依頼**できる（署名鍵は Google が持つので、アプリは出し続けられる） | 再設定を依頼する。認められるまでは、権限やリリースを見張る |
| Google Play のサービスアカウントの鍵 | 新しい鍵を作り、古い鍵を消す | **すぐ鍵を消す**。テストトラック（公開テストを含む）を確かめ、身に覚えのないものは止める |

漏れたかもしれないときは:

- どこから漏れたかにかかわらず、**鍵そのものを取り消して入れ替え**、Secrets と予備の両方を新しくします。
- Actions の実行の記録と、ストアの操作の記録（アップロードされたビルド、テストトラックのリリース）を確かめます。
- 予備から漏れたおそれがあれば、パスワード管理ツールを開ける人と、そのアカウントの守り（2 段階認証など）も見直します。

## 9. プランによる違い

非公開リポジトリで使える機能は、プランで違います。公開リポジトリなら、**独自の役割を除いて** Free で使えます（独自の役割は、公開・非公開に関係なく Enterprise）。

| 機能 | Free | Pro（個人） | Team（組織） | Enterprise |
| --- | --- | --- | --- | --- |
| ルールセット・ブランチの保護 | 使えない | 使える | 使える | 使える |
| Environment・Environment secrets | 使えない | 使える | 使える | 使える |
| Deployment branches and tags | 使えない | 使える | 使える | 使える |
| Required reviewers・Wait timer | 使えない | 使えない | **使えない** | 使える |
| 独自のリポジトリの役割 | 使えない | 使えない | 使えない | 使える |

- この方針は、**Team プランで実現できる範囲**で組み立てています。一人なら Pro でも使えます。複数の人で権限を管理するなら、組織（Team）に置きます。
- 料金や機能は変わることがあるので、設定の前に GitHub のドキュメントで確かめてください。
