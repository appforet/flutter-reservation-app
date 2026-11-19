import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'menu_repository.g.dart';

/// メニューの読み込み。書き込みはメニュー管理（#12）で足す。
abstract interface class MenuRepository {
  /// 公開中のメニューを、追加した順（`createdAt` の順）に購読する。
  Stream<List<Menu>> watchPublishedMenus({required String storeId});

  /// [menuId] のメニューを、非公開のものも含めて 1 回だけ読む。ないとき、または
  /// 形が正しくないときは `null`。予約の確定の直前に、選んだメニューが変わって
  /// いないかを確かめるために使う。
  Future<Menu?> fetchMenu({required String storeId, required String menuId});
}

/// メニューのリポジトリ。`main.dart` で Firestore の実装に、テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
MenuRepository menuRepository(Ref ref) =>
    throw UnimplementedError('main.dart またはテストで差し替える');
