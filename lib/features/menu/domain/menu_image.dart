/// メニューの画像の種類。アプリに同梱した 5 種類の画像と、既定の 1 枚。
///
/// Firestore のメニューの `imageKey`（任意の文字列）と、同梱の画像のファイルの
/// 対応は、この列挙型だけで持つ。`imageKey` の 5 つの値は、開発者用のスクリプト
/// （`tool/firebase/src/seed_data.ts`）と、セキュリティルール（`firestore.rules` の
/// `isMenuImageKey`）でも同じ綴りで使うので、変えない（3 か所が同じことは
/// `tool/firebase/test/unit/constants.test.ts` で確かめている）。
enum MenuImage {
  /// 全身
  fullBody(imageKey: 'full_body', assetPath: '$_dir/full_body.webp'),

  /// 肩と首
  shoulderNeck(
    imageKey: 'shoulder_neck',
    assetPath: '$_dir/shoulder_neck.webp',
  ),

  /// 腰
  lowerBack(imageKey: 'lower_back', assetPath: '$_dir/lower_back.webp'),

  /// 足
  legs(imageKey: 'legs', assetPath: '$_dir/legs.webp'),

  /// ストレッチ
  stretch(imageKey: 'stretch', assetPath: '$_dir/stretch.webp'),

  /// 既定の画像。`imageKey` を持たないメニューと、アプリが知らない値のメニューに出す。
  /// スタッフは選べない（`imageKey` の値を割り当てない）。
  fallback(imageKey: null, assetPath: '$_dir/default.webp');

  const MenuImage({required this.imageKey, required this.assetPath});

  /// Firestore に保存する値。既定の画像は `null`。
  final String? imageKey;

  /// 同梱の画像のパス（`pubspec.yaml` の `flutter: assets:` に登録してある）。
  final String assetPath;

  /// スタッフがメニューの編集で選べる画像（既定の画像を除く 5 種類）。
  static final List<MenuImage> selectable = List.unmodifiable(
    values.where((image) => image.imageKey != null),
  );

  /// `imageKey` の文字列から画像の種類を求める。
  ///
  /// 値がない（`null`・空文字）か、アプリが知らない値のときは、エラーにせず
  /// [fallback] を返す。新しい版のアプリが足した値を古い版が読んだときにも、
  /// 画面が壊れないようにするためである。
  static MenuImage fromImageKey(String? imageKey) {
    for (final image in selectable) {
      if (image.imageKey == imageKey) {
        return image;
      }
    }
    return fallback;
  }
}

const _dir = 'assets/images/menu';
