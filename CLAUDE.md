## ACT Workflow

ACT workflow storage for new Specs is configured in `.act/config.yaml`.

ACT workflow semantics, Workflow Storage selection, artifact vocabulary, and domain-doc guidance are defined in `.act/workflow.md`.

## ACT 運用ルール

- ACT の質問・仕様書・作業項目の本文は日本語で書く（見出し・Status 等のキーワード・L# の ID は英語のまま）
- 仕様書・作業項目の見出しには、英語の後ろに全角かっこで日本語を併記する（例: `## Requirements（要件）`）。ただし `## Interview Ledger` は ACT が区切りとして読むので、文字を変えない
- ユーザーストーリーは「〜として、〜したい。〜のためである。」の直訳調にせず、「誰が、何をできるか（その結果どうなるか）」の自然な日本語で書く（例: 「お客さんは、予定が変わったとき、前日までなら自分の予約をキャンセルして枠を空けられる。」）
- コミットメッセージは Conventional Commits 形式。種類（feat/fix など）とスコープは英語、要約と本文は日本語で書く
- 検証コマンド: fvm flutter analyze / fvm flutter test（Flutter の版は `.fvmrc` で 3.47.5 に固定している。fvm を通さない `flutter` では動かない）
- firebase deploy などの本番反映は実行しない（ユーザーが行う）
- データの形・処理の順番・構成・画面のつながりを変えるとき（実装・レビューとも）は、[docs/architecture.md](docs/architecture.md) の「図を直すルール」に従い、同じ PR で該当する図を直す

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
