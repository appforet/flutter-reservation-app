import 'package:freezed_annotation/freezed_annotation.dart';

part 'menu.freezed.dart';

/// メニュー（`stores/{storeId}/menus/{menuId}`）。
///
/// 画像は持たない。画面には、デザイン案と同じ「画像」の枠（プレースホルダ）を出す
/// （同梱の画像は #99 でやめた。画像のアップロードは後続の作業で足す）。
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
  }) = _Menu;
}

/// [menus] のうち公開中のものだけを、順を保って残す。お客さんに出すメニュー（要件 55）。
List<Menu> publishedMenusOf(List<Menu> menus) => [
  for (final menu in menus)
    if (menu.isPublished) menu,
];
