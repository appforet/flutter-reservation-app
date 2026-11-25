# 同梱の画像

## メニューの画像（`menu/`）

メニューのカードなどに出す画像です。種類の名前（Firestore の `imageKey`）と
ファイルの対応は [lib/features/menu/domain/menu_image.dart](../../lib/features/menu/domain/menu_image.dart) の `MenuImage` だけで持ちます。

| ファイル | `imageKey` | 内容 |
| --- | --- | --- |
| `menu/full_body.webp` | `full_body` | 全身 |
| `menu/shoulder_neck.webp` | `shoulder_neck` | 肩と首 |
| `menu/lower_back.webp` | `lower_back` | 腰 |
| `menu/legs.webp` | `legs` | 足 |
| `menu/stretch.webp` | `stretch` | ストレッチ |
| `menu/default.webp` | （なし） | 既定の画像。`imageKey` がない、またはアプリが知らない値のメニューに出す |

### 出どころとライセンス

すべて、このリポジトリの作者が Google Gemini の画像生成（Nano Banana）で作ったイラストです。
写真や、ほかの人の素材は使っていません。生成した画像の利用は、Google の生成 AI の利用規約に従います。

### 形式と大きさ

- 1600×1200（横 4: 縦 3）の WebP（品質 82）。6 枚とも同じ大きさにそろえる。
- 生成した元の画像（2400×1792 の JPEG）は、中央を基準に 4:3 に切り取ってから、比率を変えずに縮めた。

```sh
magick 元の画像.jpeg -gravity center -crop 2388x1791+0+0 +repage -resize 1600x1200 -strip \
  -quality 82 -define webp:method=6 menu/full_body.webp
```

`pubspec.yaml` では `assets/images/menu/` をフォルダごと登録しているので、画像を足したり名前を変えたりしたときに直すのは `MenuImage` だけです。
この README を `menu/` の中に置かないのは、フォルダの中のファイルがすべてアプリに同梱されるためです。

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
