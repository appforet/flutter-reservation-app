import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_repository.dart';

import 'fake_value_stream.dart';

/// 初期データと同じ 3 つのメニュー（追加した順）。
const seedMenus = [
  Menu(
    id: 'zenshin-60',
    name: '全身整体',
    durationMinutes: 60,
    priceYen: 6000,
    isPublished: true,
    imageKey: 'full_body',
  ),
  Menu(
    id: 'zenshin-90',
    name: '全身整体',
    durationMinutes: 90,
    priceYen: 8500,
    isPublished: true,
    imageKey: 'full_body',
  ),
  Menu(
    id: 'kata-kubi-30',
    name: '肩・首集中ケア',
    durationMinutes: 30,
    priceYen: 3500,
    isPublished: true,
    imageKey: 'shoulder_neck',
  ),
];

/// 手書きの偽物のメニュー。公開中のメニュー（追加した順）を流し直せる。
class FakeMenuRepository implements MenuRepository {
  FakeMenuRepository({List<Menu> menus = seedMenus})
    : published = FakeValueStream(menus);

  final FakeValueStream<List<Menu>> published;

  /// [fetchMenu] で返すメニューを、公開中の一覧と別に決めるときに使う
  /// （非公開にした・消したなど。値が `null` ならないものとする）。
  final fetchOverrides = <String, Menu?>{};

  @override
  Stream<List<Menu>> watchPublishedMenus({required String storeId}) =>
      published.stream();

  @override
  Future<Menu?> fetchMenu({
    required String storeId,
    required String menuId,
  }) async {
    if (fetchOverrides.containsKey(menuId)) return fetchOverrides[menuId];
    for (final menu in published.value) {
      if (menu.id == menuId) return menu;
    }
    return null;
  }
}
