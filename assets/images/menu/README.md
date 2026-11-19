# メニューの画像

メニューのカードなどに出す画像です。種類の名前（Firestore の `imageKey`）と
ファイルの対応は [lib/features/menu/domain/menu_image.dart](../../../lib/features/menu/domain/menu_image.dart) の `MenuImage` だけで持ちます。

| ファイル | `imageKey` | 内容 |
| --- | --- | --- |
| `full_body.webp` | `full_body` | 全身 |
| `shoulder_neck.webp` | `shoulder_neck` | 肩と首 |
| `lower_back.webp` | `lower_back` | 腰 |
| `legs.webp` | `legs` | 足 |
| `stretch.webp` | `stretch` | ストレッチ |
| `default.webp` | （なし） | 既定の画像。`imageKey` がない、またはアプリが知らない値のメニューに出す |

## 出どころとライセンス

すべて、このリポジトリの作者が Google Gemini の画像生成（Nano Banana）で作ったイラストです。
写真や、ほかの人の素材は使っていません。生成した画像の利用は、Google の生成 AI の利用規約に従います。

## 形式と大きさ

- 1600×1200（横 4: 縦 3）の WebP（品質 82）。6 枚とも同じ大きさにそろえる。
- 生成した元の画像（2400×1792 の JPEG）は、中央を基準に 4:3 に切り取ってから、比率を変えずに縮めた。

```sh
magick 元の画像.jpeg -gravity center -crop 2388x1791+0+0 +repage -resize 1600x1200 -strip \
  -quality 82 -define webp:method=6 full_body.webp
```

ファイルを足したり名前を変えたりしたときは、`pubspec.yaml` の `flutter: assets:` と `MenuImage` も直します。
