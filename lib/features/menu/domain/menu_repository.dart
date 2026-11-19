import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'menu_repository.g.dart';

/// メニューの読み込み。書き込みはメニュー管理（#12）で足す。
// 実装を差し替えるためのインターフェースなので、メソッドは 1 つでよい。
// ignore: one_member_abstracts
abstract interface class MenuRepository {
  /// 公開中のメニューを、追加した順（`createdAt` の順）に購読する。
  Stream<List<Menu>> watchPublishedMenus({required String storeId});
}

/// メニューのリポジトリ。`main.dart` で Firestore の実装に、テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
MenuRepository menuRepository(Ref ref) =>
    throw UnimplementedError('main.dart またはテストで差し替える');
