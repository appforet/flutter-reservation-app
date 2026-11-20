import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_input.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'menu_repository.g.dart';

/// メニューの読み書き。
///
/// 読み込みは、非公開のものも含めたすべてを購読する 1 つだけにする。お客さんに出す
/// 公開中のメニューは、その結果を [publishedMenusOf] で絞って作る。
/// 書き込みは `runTransaction` で行い（技術的な決定 9）、失敗は
/// `WriteException`（`lib/core/errors/write_exception.dart`）に変えて投げる（技術的な決定 52）。
/// メニューの削除はない（要件 55）。
abstract interface class MenuRepository {
  /// 非公開のものも含めたすべてのメニューを、追加した順（`createdAt` の順）に購読する。
  Stream<List<Menu>> watchAllMenus({required String storeId});

  /// [menuId] のメニューを、非公開のものも含めて 1 回だけ読む。ないとき、または
  /// 形が正しくないときは `null`。予約の確定の直前に、選んだメニューが変わって
  /// いないかを確かめるために使う。
  Future<Menu?> fetchMenu({required String storeId, required String menuId});

  /// 新しく追加するメニューの ID を決める（通信はしない）。
  ///
  /// 追加の画面は、開いたときに 1 回だけ決めて、保存のやり直しでも同じ ID を使う。
  /// 時間切れで失敗と出たのに実はサーバーに届いていたときも、やり直しで同じ
  /// メニューが 2 つできないようにするためである。
  String newMenuId({required String storeId});

  /// [menuId] のメニューを [menu] の内容で追加する。
  ///
  /// すでにあるとき（前の保存が届いていたとき）は、[updateMenu] と同じように書き換える。
  /// 追加した日時（`createdAt`）はサーバーの時刻にするので、一覧の最後に並ぶ（要件 56）。
  Future<void> addMenu({
    required String storeId,
    required String menuId,
    required MenuInput menu,
  });

  /// [menuId] のメニューを [menu] の内容に書き換える。追加した日時は変えない。
  /// メニューがないときは失敗する。
  Future<void> updateMenu({
    required String storeId,
    required String menuId,
    required MenuInput menu,
  });
}

/// メニューのリポジトリ。`app_container.dart` で Firestore の実装に、テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
MenuRepository menuRepository(Ref ref) =>
    throw UnimplementedError('app_container.dart またはテストで差し替える');
