# 開発の進め方

要件を決めてから `main` に入れるまでの手順と、仕様書・作業項目の Issue の書き方です。

- 今の要件は [requirements.md](../1-requirements/requirements.md)、構成は [architecture.md](../3-detailed-design/architecture.md)、データモデルは [data-model.md](../3-detailed-design/data-model.md)、処理の順番は [sequences.md](../3-detailed-design/sequences.md)、用語は [GLOSSARY.md](../../GLOSSARY.md) にあります。
- 書き方・コミット・PR・レビューの決まりの正本は [CLAUDE.md](../../CLAUDE.md) です。ここには、流れを追うのに要る決まりだけを書きます。食い違ったら CLAUDE.md に従い、この文書を直してください。

## ACT について

これまでの仕様書と作業項目は、有料のツール ACT（Agentic Coding Toolkit。Code with Andrea）のスキル（`act-interview` など）で作ってきました。

- ACT の本体はリポジトリに入っておらず、開発者ごとに買って自分の PC に入れます。リポジトリにあるのは、ACT のスキルが読む設定の [.act/](../../.act/) だけです。アプリのビルド・テスト・動作は、ACT に依存しません。
- **ACT がなくても、この文書の手順で同じ形の Issue を作れます。** 仕様書と作業項目は普通の GitHub Issue で、ACT がなくても読めます。
- ACT を持っている人は、下の「[ACT を使うとき](#act-を使うとき)」の表のスキルで、同じ手順を進められます。成果物の形は、どちらでも同じにします。

## 全体の流れ

1. **要件を読む**: [docs/1-requirements/requirements.md](../1-requirements/requirements.md) を今の要件として読み、どの節を変えるかを決めます。今後の候補は requirements.md の「今後の候補」にあります。
2. **質問で決める**: 決めていない点を 1 つずつ質問にして、推奨の答えと理由を付けて決めます。決めたことは、仕様書の Interview Ledger に残します（下の書き方）。
3. **仕様書を作る**: 決めたことを仕様書の Issue にまとめます。ラベルは `spec` です。
4. **仕様書を見直す**: 今のコード・requirements.md・詳細設計書（architecture.md・data-model.md・sequences.md）と食い違っていないか、足りない状態（読み込み中・失敗・空など）がないかを確かめて、仕様書を直します。
5. **作業項目に分ける**: 仕様書を、1 つずつ動くものを作れる作業項目の Issue に分けます。ラベルは `work-item` で、仕様書の子の Issue（`gh issue create --parent <仕様書の番号>`）にします。
6. **実装する**: 作業項目 1 つにつき、ブランチ 1 本と PR 1 つにします。
7. **レビューとマージ**: PR ごとにレビューを行い、指摘への対応を済ませてから、`main` にスカッシュマージします。

## 仕様書の書き方

本文は日本語で書きます。見出しは英語のあとに全角かっこで日本語を付けます（`## Interview Ledger` だけは英語のまま）。手本は [#134](https://github.com/appforet/flutter-reservation-app/issues/134) と [#112](https://github.com/appforet/flutter-reservation-app/issues/112) です。

| 見出し | 書くこと |
| --- | --- |
| `## Problem（課題）` | 今、何が困っているか。元になった仕様書やデザイン案に触れる。 |
| `## Proposed Outcome（目指す結果）` | この仕様書が終わったあと、誰が何をできるようになっているか。 |
| `## User Stories（ユーザーストーリー）` | 番号付きで、「誰が、どんなとき、何をできるか（その結果どうなるか）」の形（例: 「お客さんは、予定が変わったとき、前日までなら自分の予約をキャンセルして枠を空けられる。」「スタッフは、〜」）。「〜として、〜したい」の直訳調にしない。 |
| `## Requirements（要件）` | 番号付き（仕様書の中で通し番号）。画面やまとまりごとに `###` で分ける。文言・数・境目（ちょうどのとき・空のとき・失敗したとき）まで書く。 |
| `## Technical Decisions（技術的な決定）` | データの置き場所と項目・処理の置き場所・ルールなど。番号付き。 |
| `## Testing Strategy（テストの方針）` | 何を単体テスト・ウィジェットテスト・ルールのテストで確かめるか。 |
| `## Out of Scope（対象外）` | やらないこと。理由の L 番号を付ける。 |
| `## Open Questions（未決の点）` | 実装は進められるが、まだ決めていないこと（なければ省く）。 |
| `## Follow-Ups（後続の Spec の候補）` | 次の仕様書に回すもの（なければ省く）。 |
| `## Notes（メモ）` | デザイン案のファイル、元になった Issue や PR など。 |
| `## Interview Ledger` | 決めるまでの質問と答え（下の書き方）。**必ず本文の最後に置く。** 長いので `<details>` で畳む。 |

- 要件・決定・ストーリーの文の終わりに、根拠の Ledger の番号を `[L3]` のように付けます。
- 前の仕様書の要件を置き換えるときは、どの仕様書のどの要件を置き換えるかを書きます。
- ACT は、最初の `## Interview Ledger` の見出しから後ろを、すべて Ledger として読みます。そのため、この見出しの後ろにほかの見出しを置きません。畳み方は次の形です。

  ```markdown
  ## Interview Ledger

  <details>
  <summary>Show Interview Ledger</summary>

  ### L1
  …

  </details>
  ```

### Interview Ledger の書き方

質問 1 つにつき `### L1`・`### L2` と番号を振り、次の項目を書きます。`Status`・`Question`・`Answer`・`Decision` は必ず書き、ほかの項目は要るときだけ書きます（今までの仕様書でも、`Reason` は半分ほどの質問にしか書いていません）。

```markdown
### L1

Status: current（または deferred）

Question: 何を決めるのか（1 つの質問に 1 つのこと）。

Recommended Answer: 推奨の答え（推奨を出さずに聞いたときは省く）。

Answer: 実際の答え（「推奨のとおり」など）。

Answer History:
- 推奨や答えを途中で変えたときの、前の形と変えた理由（なければ省く）。

Decision: 決めたこと（要件や決定に引用できる 1〜2 文）。

Reason: そう決めた理由（Decision だけで分かるときは省く）。

Examples:
- 答えを取り違えないための具体的な例（なければ省く）。

Source: 答えの出どころが質問への答えでないとき、その出どころ（見せてもらった画面・資料・添えられた依頼など。なければ省く）。

Negative Requirements:
- この決定から、やらないと決まったこと（なければ省く）。
```

`Status` の値は次の 2 つです。

- `current`: 決まっていて、仕様書のどこかで必ず使う（要件・決定などに `[L番号]` で引く）。
- `deferred`: わざと先送りにした、またはまだ決まっていない。仕様書の `Open Questions` に書き、作業項目に分けるときも、決まったものとしては扱わない。

## 作業項目の書き方

本文の 1 行目に `Parent: #<仕様書の番号>` を書きます。手本は [#136](https://github.com/appforet/flutter-reservation-app/issues/136) です。

| 見出し | 書くこと |
| --- | --- |
| `## What to build（作るもの）` | 画面や動きを、使う人から見た形で短く。 |
| `## Required context（必要な前提）` | 実装する人が知らないと迷うこと。使う既存のファイル・プロバイダー・決定の番号、テストの道具（`test/support/` の偽物、`FixedClock` など）。仕様書を写すのではなく、要件の番号を指す。 |
| `## Acceptance criteria（受け入れ条件）` | チェックボックスで、1 つずつ確かめられる形。最後に `fvm flutter analyze`・`fvm flutter test` が通ることを入れる。 |
| `## Covers（対応する仕様）` | 対応する User Stories・Requirements・Technical Decisions・Testing Strategy・Interview Ledger の番号。 |
| `## Blocked by（先に完了が必要な作業項目）` | 先に終わっている必要がある作業項目の番号。なければ「なし」と書く（前の作業項目にある `None - ready to start` は ACT のひな形の書き方で、意味は同じ）。 |

次の見出しは、要るときだけ足します。

| 見出し | 書くこと |
| --- | --- |
| `## Blocking decisions（未決の判断）` | 実装を始める前に決めないと進められないこと。 |
| `## Open Questions（未決の点）` | 実装は進められるが、まだ決めていないこと。 |

分け方:

- 1 つの作業項目で、画面から保存まで縦につながった動くものができるようにします（データの層だけ、画面だけ、という分け方をしない）。
- 1 つの PR で読み切れる大きさにします。
- 仕様書のすべての要件が、どれかの作業項目の Covers に入っているかを確かめます。

## 実装

- **作業は worktree で行います。** 元の作業フォルダは、ほかのセッションも使うので、そこでブランチを切り替えません。

  ```sh
  git fetch origin
  git worktree add worktrees/feat/135-create-profile -b feat/135-create-profile origin/main
  cd worktrees/feat/135-create-profile
  make setup
  ```

  - ブランチ名は「種類/Issue 番号-内容」です（[Issue #1](https://github.com/appforet/flutter-reservation-app/issues/1) の技術的な決定 38）。`worktrees/` は `.gitignore` に入っています。
  - 生成コード（`*.freezed.dart`・`*.g.dart`）はリポジトリに入っていないので、worktree を作ったら、最初に `make setup`（パッケージの取得とコード生成）を実行します。しないと `fvm flutter analyze` と `fvm flutter test` が通りません。
  - 片付けるときは、元の作業フォルダ（リポジトリの直下）に戻ってから、worktree とローカルのブランチの両方を消します。スカッシュマージしたブランチは `git branch -d` では消せないので、`-D` を使います。

  ```sh
  cd ../../..
  git worktree remove worktrees/feat/135-create-profile
  git branch -D feat/135-create-profile
  ```
- 判定・変換・計算は、TDD（失敗するテストを 1 つ書く → 通る最小の実装 → 整える）で進めます。
- 画面を変えたら、スクリーンショットとデザイン案（`docs/2-basic-design/design/`）を並べて PR に貼ります。
- 確かめるコマンドは `fvm flutter analyze` と `fvm flutter test` です（Flutter の版を `.fvmrc` で固定しているので、`fvm` を通す）。
- 要件を変える PR では、同じ PR で [docs/1-requirements/requirements.md](../1-requirements/requirements.md) を直します。データの形・処理の順番・構成・画面のつながりを変えるときは、[docs/3-detailed-design/architecture.md](../3-detailed-design/architecture.md#3-図を直すルール) の「図を直すルール」に従って図も直します。

## PR・レビュー・マージ

- コミットメッセージ、レビューの接頭辞（`[must]` など）、指摘への返信とスレッドの解決のしかたは [CLAUDE.md](../../CLAUDE.md) に従います。
- PR の本文で作業項目を閉じるときは `Closes #番号`、仕様書に触れるときは `Refs #番号`（閉じない）を使います。
- `main` へはスカッシュマージします。本番への反映（`firebase deploy` など）は、権限を持つ人が行います。

## ACT を使うとき

ACT を持っている人は、各手順を次のスキルで進められます。どちらで進めても、Issue の形はこの文書のとおりにします。

| 手順 | ACT のスキル |
| --- | --- |
| 2. 質問で決める | `act-interview-flutter` |
| 3. 仕様書を作る | `act-create-spec-flutter` |
| 4. 仕様書を見直す | `act-refine-spec-flutter` |
| 5. 作業項目に分ける | `act-create-issues-flutter` |
| 6. 実装する | `act-implement-flutter`、`act-git-worktree` |

- ACT が仕様書を GitHub Issue に書くのは、[.act/config.yaml](../../.act/config.yaml) の設定によるものです。
- ACT は `## Interview Ledger` の見出しを区切りとして読むので、この見出しは変えないでください。
- ACT は、ラベル（`spec`・`work-item`）も子の Issue（sub-issue）の関係も付けません。ACT を使ったときも、Issue を作ったあとに手で付けます。

```sh
# 仕様書
gh issue edit <番号> --add-label spec
# 作業項目
gh issue edit <番号> --add-label work-item --parent <仕様書の番号>
```
