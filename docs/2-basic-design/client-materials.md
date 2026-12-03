# クライアント向けの資料と画面のデザイン案

仕様の説明資料・画面遷移図・画面のデザイン案の置き場所と、デザインを直す手順です。色・文字・余白・部品・言葉づかいの決まりは [design-system.md](design-system.md) にあります。新しい画面を作るときは、先にそちらを読んでください。

## 1. 資料の置き場所

資料は、このリポジトリを正本として管理します。Firebase Hosting には上げません（Hosting に公開するのはアプリの Web 版だけ）。

- このリポジトリは公開しているので、`docs/` は GitHub で誰でも読めます。見せてはいけない内容は置かないでください。
- Claude の Artifact は作業用です。アカウントに属し、担当者が替わると URL が変わるので、お客さまには Artifact の URL を渡さないでください。

| 資料 | 置き場所 | 見方 |
| --- | --- | --- |
| 画面遷移図（Markdown と画像） | [screen-flow.md](screen-flow.md) と `docs/2-basic-design/screen-flow/` | GitHub の上でそのまま読める |
| 入口のページ | `docs/2-basic-design/client/index.html` | clone して手元のブラウザで開く（GitHub の上で開くと HTML のソースが出る） |
| 仕様の説明資料 | `docs/2-basic-design/client/reservation-overview.html` | 同上 |
| 画面遷移図（HTML） | `docs/2-basic-design/client/screen-flow.html`（生成） | 同上 |
| 画面のデザイン案（一覧・1 画面ずつ） | `docs/2-basic-design/client/design/`（生成） | 同上（一覧は `design/index.html`） |

- **お客さまや引き継ぎ先に渡すとき**は、`docs/2-basic-design/screen-flow.md` と `docs/2-basic-design/screen-flow/` を渡します（[GitHub の docs/2-basic-design/screen-flow.md](https://github.com/appforet/flutter-reservation-app/blob/main/docs/2-basic-design/screen-flow.md) を伝えるか、2 つをまとめて渡す）。HTML の資料も渡すなら、`docs/2-basic-design/client/` をフォルダごと渡し、ブラウザで `index.html` を開いてもらいます（フォントを読むので、ネットにつながっている必要がある）。
- `docs/2-basic-design/client/` は `web/` の外にあるので、`flutter build web` に入らず、Hosting にも上がりません。
- 以前 Hosting に置いていた `/client/` の URL を開くと、GitHub の `docs/2-basic-design/screen-flow.md` に移ります（`firebase.json` の `redirects`。アプリの URL の書き換え（`rewrites`）より先に効くので、アプリは開きません）。

## 2. 画面のデザイン案

`docs/2-basic-design/design/` は、Claude の Artifact の Design 形式の元データです。

| ファイル | 中身 |
| --- | --- |
| `canvas.json` | 画面の並び順・グループ・メモ |
| `*.dc.html` | 1 ファイル 1 画面（28 枚） |

- `*.dc.html` の画面は、起動・アカウント、ホーム・お店・マイページ、予約の流れ、管理者の画面、配色の候補とアプリのアイコンの案、ダイアログ・ボトムシート・トーストの一覧です。
- 各画面の「カラーパターン」の調整項目（4 つの配色）は Artifact のまま残しています。アプリは「森グリーン」だけを使い、生成するプレビューも既定の森グリーンで描きます。
- `*.dc.html` は Design 専用の書き方（`{{ }}`・`<sc-for>`・`<sc-if>`）を含むので、そのままではブラウザで正しく表示できません。次のスクリプトで生成します。

| コマンド | すること | 要るもの |
| --- | --- | --- |
| `node tool/design_preview/build.mjs` | 生成する: `docs/2-basic-design/client/design/`（静的な HTML）・`docs/2-basic-design/client/screen-flow.html`・`docs/2-basic-design/screen-flow.md` | Node.js 18 以上 |
| `node tool/design_preview/build.mjs --check`（`make check-design`。CI でも実行） | 生成結果が元データと一致しているかを確かめる | Node.js 18 以上 |
| `node tool/design_preview/capture.mjs`（`make capture-design`） | `docs/2-basic-design/screen-flow/` の画像を撮り直す | Node.js 22 以上と Google Chrome、ネットの接続（フォントを読む） |

どれも依存パッケージはありません。

- 生成したもの（`docs/2-basic-design/client/design/`・`docs/2-basic-design/client/screen-flow.html`・`docs/2-basic-design/screen-flow.md`）は、直接編集しないでください。一覧ページと画面遷移図のレイアウトはスクリプトで決まるので、生成し直しても形は変わりません。
- 画面遷移図の画像（`docs/2-basic-design/screen-flow/` の PNG）は、生成のあとに `capture.mjs` で撮り直します。PNG はフォントや OS で細かく変わるので、`--check` は画像の中身を比べず、要る画像がそろっているか・要らない画像がないかだけを確かめます。**画面やつながりを変えたのに撮り直し忘れても、CI は落ちない**ので、デザインを直したときは必ず撮り直してください。
- 画面遷移図では、どの画面も 390×844 の端末で開いたときの見た目にして縮小します。縦に長い画面は、上のバーと下のタブ・ボタンを残して、間の中身が切れます（`build.mjs` の `PHONE_FRAME_HEAD`）。「実物の大きさで開く」と一覧ページでは、全体を表示します。
- 画面遷移図に載せる画面・つながり・矢印の言葉は、`tool/design_preview/build.mjs` の `SCREEN_FLOW` に書きます（`canvas.json` は Artifact から書き戻すと上書きされるので、そこには書かない）。デザイン案に画面を足したり名前を変えたりしたら、`SCREEN_FLOW` の載せる画面か載せない画面のどちらかに入れます。どちらにもない画面があると、生成と `--check` が失敗します。
- 仕様の説明資料の画面の例は、`docs/2-basic-design/client/design/screens/` をそのまま埋め込んでいます。デザインを直して生成し直すと、説明資料の画面も変わります。

## 3. デザインを更新する手順

1. `docs/2-basic-design/design/` を Design の Artifact に読み込みます（今の元データは、利用者の Artifact「ななかまど整体 予約アプリ」から取り込んだもの）。手元にない場合は、Claude に「`docs/2-basic-design/design/` から Design の Artifact を作って」と頼めば作り直せます。
2. Artifact で画面を直します。
3. 直した `canvas.json` と `*.dc.html` を `docs/2-basic-design/design/` に書き戻します。
4. `node tool/design_preview/build.mjs` で生成し、続けて `node tool/design_preview/capture.mjs` で画面遷移図の画像を撮り直して、生成結果と画像も一緒にコミットします。
5. お客さまや引き継ぎ先に渡しているときは、新しい `docs/2-basic-design/screen-flow.md` と `docs/2-basic-design/screen-flow/`（HTML の資料も渡しているなら `docs/2-basic-design/client/`）を渡し直します。
6. アプリの画面も直したら、README のスクリーンショットを `make screenshots` で撮り直します（[development.md](../development/development.md#7-readme-のスクリーンショット)）。
