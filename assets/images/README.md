# 同梱の画像

メニューの画像は同梱しません。画面には、デザイン案と同じ「画像」の枠（プレースホルダ）を出します
（同梱の 5 種類の画像は #99 でやめました。画像のアップロードは後続の作業で足します）。

## ホームの見出しの写真（`home/`）

ホームのいちばん上に出す、施術室の画像です（#33 要件 10）。パスは
[lib/features/home/presentation/home_page.dart](../../lib/features/home/presentation/home_page.dart) の `HomePage.storePhotoAsset` だけで持ちます。

| ファイル | 内容 |
| --- | --- |
| `home/store.webp` | 施術室（窓・施術台・照明・観葉植物）のイラスト |

### 出どころとライセンス

このリポジトリの作者が、前のデザイン案のホームの見出しの絵を SVG で描いたものです
（今の `docs/design/` は #88 で新しいデザイン案に置き換えたので、元の絵は入っていません）。
写真や、ほかの人の素材は使っていません。元の SVG は [home_store.svg](home_store.svg) です
（`home/` の中に置くとアプリに同梱されるので、この直下に置いています）。

### 形式と大きさ

- 1432×784（前のデザイン案の 358×196 の 4 倍）の WebP（品質 90）。
- 元の SVG から次のように書き出した（ImageMagick の内蔵の SVG の描画はグラデーションが崩れるので、`rsvg-convert` を使う）。

```sh
rsvg-convert -w 1432 -h 784 home_store.svg -o store.png
magick store.png -strip -quality 90 -define webp:method=6 home/store.webp
```
