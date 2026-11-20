import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';

part 'menu.freezed.dart';

/// メニュー（`stores/{storeId}/menus/{menuId}`）。
@freezed
abstract class Menu with _$Menu {
  const factory Menu({
    /// メニューの ID。
    required String id,

    /// メニューの名前。
    required String name,

    /// 所要時間（分）。30・60・90・120 のどれか。
    required int durationMinutes,

    /// 料金（円、税込）。
    required int priceYen,

    /// 公開中か。非公開のメニューはお客さんに表示しない。
    required bool isPublished,

    /// 画像の種類（#33 要件 19）。ない、またはアプリが知らない値なら既定の画像。
    /// 保存されている値が文字列でないときも `null`。
    String? imageKey,

    /// 保存されているデータに `imageKey` の項目があるか（値が文字列でない・`null` の
    /// ときも `true`）。ルールは `imageKey` を持つメニューから `imageKey` を消すことを
    /// 許さないので、編集ではこれが `true` なら画像を選ばずに保存できない（#33 要件 21）。
    @Default(false) bool hasStoredImageKey,
  }) = _Menu;
  const Menu._();

  /// 表示する画像。
  MenuImage get image => MenuImage.fromImageKey(imageKey);
}

/// [menus] のうち公開中のものだけを、順を保って残す。お客さんに出すメニュー（要件 55）。
List<Menu> publishedMenusOf(List<Menu> menus) => [
  for (final menu in menus)
    if (menu.isPublished) menu,
];
