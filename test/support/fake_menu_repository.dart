import 'dart:async';

import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_input.dart';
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

/// 手書きの偽物のメニュー。非公開のものも含むすべてのメニュー（追加した順）を
/// 流し直せる。お客さん向けの購読には、そのうち公開中のものだけを流す。
///
/// 書き込みは、購読している全員に新しい値を流す（スタッフの保存が、お客さんの
/// メニュー選択にすぐ届くことの再現）。
class FakeMenuRepository implements MenuRepository {
  FakeMenuRepository({List<Menu> menus = seedMenus})
    : all = FakeValueStream(menus);

  /// すべてのメニュー（追加した順）。
  final FakeValueStream<List<Menu>> all;

  /// [fetchMenu] で返すメニューを、一覧と別に決めるときに使う
  /// （非公開にした・消したなど。値が `null` ならないものとする）。
  final fetchOverrides = <String, Menu?>{};

  /// 呼ばれた書き込みの記録（`addMenu`・`updateMenu:<id>`）。
  final writes = <String>[];

  /// 次の書き込みで投げるエラー（ふつうは `WriteException`）。投げたときは、値を変えない。
  Exception? nextWriteError;

  /// 書き込みを止めておくための仕掛け。完了させるまで書き込みが終わらない。
  Completer<void>? writeGate;

  /// [addMenu] で振る ID の連番。
  int _nextId = 1;

  @override
  Stream<List<Menu>> watchPublishedMenus({required String storeId}) => all
      .stream()
      .map((menus) => [
            for (final menu in menus)
              if (menu.isPublished) menu,
          ]);

  @override
  Stream<List<Menu>> watchAllMenus({required String storeId}) => all.stream();

  @override
  Future<Menu?> fetchMenu({
    required String storeId,
    required String menuId,
  }) async {
    if (fetchOverrides.containsKey(menuId)) return fetchOverrides[menuId];
    for (final menu in all.value) {
      if (menu.id == menuId) return menu;
    }
    return null;
  }

  @override
  Future<String> addMenu({
    required String storeId,
    required MenuInput menu,
  }) async {
    await _write('addMenu');
    final id = 'new-${_nextId++}';
    all.emit([...all.value, _toMenu(id, menu, imageKey: null)]);
    return id;
  }

  @override
  Future<void> updateMenu({
    required String storeId,
    required String menuId,
    required MenuInput menu,
  }) async {
    await _write('updateMenu:$menuId');
    final index = all.value.indexWhere((saved) => saved.id == menuId);
    if (index < 0) throw const WriteNetworkException();
    // 本物と同じく、画像を選んでいなければ、保存済みの imageKey を残す。
    final updated = _toMenu(
      menuId,
      menu,
      imageKey: all.value[index].imageKey,
    );
    all.emit([...all.value]..[index] = updated);
  }

  Future<void> _write(String name) async {
    writes.add(name);
    final gate = writeGate;
    if (gate != null) await gate.future;
    final error = nextWriteError;
    if (error != null) {
      nextWriteError = null;
      throw error;
    }
  }

  static Menu _toMenu(String id, MenuInput menu, {required String? imageKey}) =>
      Menu(
        id: id,
        name: menu.name,
        durationMinutes: menu.durationMinutes,
        priceYen: menu.priceYen,
        isPublished: menu.isPublished,
        imageKey: menu.image?.imageKey ?? imageKey,
      );
}
