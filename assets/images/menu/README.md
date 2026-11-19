# メニューの画像

メニューのカードなどに出す画像です。種類の名前（Firestore の `imageKey`）と
ファイルの対応は [lib/features/menu/domain/menu_image.dart](../../../lib/features/menu/domain/menu_image.dart) の `MenuImage` だけで持ちます。

| ファイル | `imageKey` | 内容 |
| --- | --- | --- |
| `full_body.png` | `full_body` | 全身 |
| `shoulder_neck.png` | `shoulder_neck` | 肩と首 |
| `lower_back.png` | `lower_back` | 腰 |
| `legs.png` | `legs` | 足 |
| `stretch.png` | `stretch` | ストレッチ |
| `default.png` | （なし） | 既定の画像。`imageKey` がない、またはアプリが知らない値のメニューに出す |

## 出どころとライセンス

すべて、このリポジトリの [tool/images/generate_menu_images.py](../../../tool/images/generate_menu_images.py) で一から描いたものです。
写真や外部の素材は使っていません。ライセンスはリポジトリ全体と同じ（[LICENSE](../../../LICENSE)）です。

描き直すときは、スクリプトを直して `python3 tool/images/generate_menu_images.py` を実行します（Pillow が必要）。
ファイルを足したり名前を変えたりしたときは、`pubspec.yaml` の `flutter: assets:` と `MenuImage` も直します。
