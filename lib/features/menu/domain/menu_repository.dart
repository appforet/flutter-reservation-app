import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_input.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'menu_repository.g.dart';

/// メニューの読み書き。
///
/// 読み込みは、お客さん向け（公開中だけ）とスタッフ向け（非公開を含むすべて）を分ける。
/// 書き込みは `runTransaction` で行い（技術的な決定 9）、失敗は
/// `WriteException`（`lib/core/errors/write_exception.dart`）に変えて投げる（技術的な決定 52）。
/// メニューの削除はない（要件 55）。
abstract interface class MenuRepository {
  /// 公開中のメニューを、追加した順（`createdAt` の順）に購読する。お客さん向け。
  Stream<List<Menu>> watchPublishedMenus({required String storeId});

  /// 非公開のものも含めたすべてのメニューを、追加した順に購読する。スタッフ向け。
  Stream<List<Menu>> watchAllMenus({required String storeId});

  /// メニューを追加し、新しいメニューの ID を返す。追加した日時（`createdAt`）は
  /// サーバーの時刻にするので、一覧の最後に並ぶ（要件 56）。
  Future<String> addMenu({required String storeId, required MenuInput menu});

  /// [menuId] のメニューを [menu] の内容に書き換える。追加した日時は変えない。
  Future<void> updateMenu({
    required String storeId,
    required String menuId,
    required MenuInput menu,
  });

  /// [menuId] のメニューを、非公開のものも含めて 1 回だけ読む。ないとき、または
  /// 形が正しくないときは `null`。予約の確定の直前に、選んだメニューが変わって
  /// いないかを確かめるために使う。
  Future<Menu?> fetchMenu({required String storeId, required String menuId});
}

/// メニューのリポジトリ。`main.dart` で Firestore の実装に、テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
MenuRepository menuRepository(Ref ref) =>
    throw UnimplementedError('main.dart またはテストで差し替える');
