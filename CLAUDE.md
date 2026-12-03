## ACT Workflow

ACT workflow storage for new Specs is configured in `.act/config.yaml`.

ACT workflow semantics, Workflow Storage selection, artifact vocabulary, and domain-doc guidance are defined in `.act/workflow.md`.

## ACT 運用ルール

ACT（Code with Andrea の有料のツール）の本体はリポジトリに入っておらず、開発者ごとに自分の PC に入れる。ACT のスキルがない環境では、`.act/` は使われないので、[docs/development/development-process.md](docs/development/development-process.md) の手順で同じ形の仕様書・作業項目を作る。この節のルールは、ACT を使わないときも同じように守る。

- ACT の質問・仕様書・作業項目の本文は日本語で書く（見出し・Status 等のキーワード・L# の ID は英語のまま）
- 仕様書・作業項目の見出しには、英語の後ろに全角かっこで日本語を併記する（例: `## Requirements（要件）`）。ただし `## Interview Ledger` は ACT が区切りとして読むので、文字を変えない
- 仕様書・作業項目の Issue を作ったら、人が一覧で見分けられるように、仕様書には `spec`、作業項目には `work-item` のラベルを付ける（ACT はラベルを読まないので、ACT の動きには影響しない。ラベルはリポジトリにあるものを使い、新しく作らない）
- 作業項目は、本文の `Parent: #N` の仕様書の子の Issue（sub-issue）にもする（`gh issue create --parent N`。あとから付けるときは `gh issue edit <番号> --parent N`）
- ユーザーストーリーは「〜として、〜したい。〜のためである。」の直訳調にせず、「誰が、何をできるか（その結果どうなるか）」の自然な日本語で書く（例: 「お客さんは、予定が変わったとき、前日までなら自分の予約をキャンセルして枠を空けられる。」）
- コミットメッセージは Conventional Commits 形式。種類（feat/fix など）とスコープは英語、要約と本文は日本語で書く
- 検証コマンド: fvm flutter analyze / fvm flutter test（Flutter の版は `.fvmrc` で 3.47.5 に固定している。fvm を通さない `flutter` では動かない）
- firebase deploy などの本番反映は実行しない（ユーザーが行う）
- 要件を変えるとき（実装・レビューとも）は、同じ PR で [docs/1-requirements/requirements.md](docs/1-requirements/requirements.md)（今の要件の正本）を直す。置き換えた要件は消して今の形だけを書き、節の「出どころ」に仕様書の番号を足す。新しい仕様書を作るときは、docs/1-requirements/requirements.md を今の要件として読む
- データの形・処理の順番・構成・画面のつながりを変えるとき（実装・レビューとも）は、[docs/3-detailed-design/architecture.md](docs/3-detailed-design/architecture.md) の「図を直すルール」に従い、同じ PR で該当する図を直す

## PR のレビューのルール

- レビューを頼まれたら、指摘をまず会話の中に出す。PR へのコメントは、ユーザーが指摘を確認して「反映して」と言ってから投稿する（`/code-review` に `--comment` を付けて直接投稿しない）
- 投稿するのは、ユーザーが選んだ指摘だけにする
- 指摘には、会話の中に出すときも、PR にコメントするときも、先頭に次のいずれかの接頭辞を付ける
  - `[must]`: 不具合・仕様違反（マージ前に必ず直す）
  - `[should]`: 直したほうがよい（直さないなら理由を返信する）
  - `[imo]`: 提案（任意）
  - `[nits]`: 細かい指摘（任意）
  - `[ask]`: 質問（返信だけでよい）
- 指摘への対応は、最初の実装とは別のコミットにして、各コメントに対応の内容を返信する
- 対応の返信が付いたら、レビューした側が修正のコミットを確かめ、スレッドごとに確認の結果を返信する
  - 直っていれば「確認しました（コミット）」と、確かめた内容を一言書いてから、スレッドを解決にする（Resolve conversation）
  - 直っていなければ、足りない点を返信し、スレッドは開いたままにする
  - スレッドを解決にするのはレビューした側だけにする（実装した側は返信だけにして、自分では解決にしない）
- 開いているスレッドが、残っている作業になる。実装のセッションには「開いているスレッドに対応して」と伝えればよい状態を保つ
- 指摘が差分の外の行に当たるとき（GitHub では行にコメントを付けられない）は、レビューの本文に、ファイルと行を書いて投稿する
