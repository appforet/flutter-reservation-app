# reservation_app

A new Flutter project.

## クライアント向けの資料

仕様の説明資料と画面のデザイン案は、このリポジトリを正本として管理し、Firebase Hosting で公開します。
Claude の Artifact は作業用で、アカウントに属するため、担当者が替わると URL が変わります。お客さまに渡す URL は Hosting のものにしてください。

| 資料 | 元データ | 公開される場所 |
| --- | --- | --- |
| 入口のページ | `web/client/index.html` | `/client/` |
| 仕様の説明資料 | `web/client/reservation-overview.html` | `/client/reservation-overview.html` |
| 画面のデザイン案（一覧） | `docs/design/`（生成元） | `/client/design/` |
| 画面のデザイン案（1 画面ずつ） | `docs/design/*.dc.html`（生成元） | `/client/design/screens/<画面名>.html` |

`web/` の中身は `flutter build web` で `build/web` にコピーされ、アプリと一緒に Hosting へ公開されます。

### 画面のデザイン案

- `docs/design/` は、Claude の Artifact の Design 形式の元データです。
  - `canvas.json`: 画面の並び順・グループ・メモ
  - `*.dc.html`: 1 ファイル 1 画面
- `*.dc.html` は Design 専用の書き方（`{{ }}`・`<sc-for>`・`<sc-if>`）を含むため、そのままではブラウザで正しく表示できません。
  次のスクリプトで、誰でも見られる静的な HTML を `web/client/design/` に生成します（Node.js 18 以上、依存パッケージなし）。

  ```sh
  node tool/design_preview/build.mjs          # 生成する
  node tool/design_preview/build.mjs --check  # 生成結果が元データと一致しているか確かめる
  ```

  一覧ページのレイアウトはスクリプトで決まるので、生成し直しても形は変わりません。`web/client/design/` は直接編集しないでください。
- 仕様の説明資料の画面の例は、`web/client/design/screens/` の画面をそのまま埋め込んでいます。デザインを直して生成し直すと、説明資料の画面も変わります。

### デザインを更新する手順

1. `docs/design/` の元データを Design の Artifact に読み込みます。
   Artifact が手元にない場合は、Claude に「`docs/design/` から Design の Artifact を作って」と頼むと、同じ内容の Artifact を作り直せます。
2. Artifact で画面を直します。
3. 直した `canvas.json` と `*.dc.html` を `docs/design/` に書き戻します。
4. `node tool/design_preview/build.mjs` を実行して、生成結果も一緒にコミットします。
5. Hosting にデプロイすると、お客さまに渡した URL の内容が新しくなります。
