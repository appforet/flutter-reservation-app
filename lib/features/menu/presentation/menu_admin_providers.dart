import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_input.dart';
import 'package:reservation_app/features/menu/domain/menu_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'menu_admin_providers.g.dart';

/// スタッフのメニュー一覧（非公開のものも含め、追加した順。要件 55・56）。
@Riverpod(retry: noRetry)
Stream<List<Menu>> staffMenus(Ref ref) => ref
    .watch(menuRepositoryProvider)
    .watchAllMenus(storeId: ref.watch(storeIdProvider));

/// メニューの保存（追加・編集）の状態（技術的な決定 26）。保存の処理中は [AsyncLoading]、
/// 失敗は [WriteException] の [AsyncError]。
@riverpod
class MenuSaver extends _$MenuSaver {
  @override
  FutureOr<void> build() {}

  /// [menu] を保存し、保存したメニューの ID を返す。[menuId] が `null` なら追加、
  /// あれば、そのメニューの編集。
  ///
  /// 失敗したとき（状態は [AsyncError]）と、処理中の二度目（何もしない）は `null` を返す。
  Future<String?> save({
    required String? menuId,
    required MenuInput menu,
  }) async {
    if (state.isLoading) return null;
    state = const AsyncLoading();
    // 書き込みの間に画面が閉じて、provider が破棄されることがあるので、先に取り出しておく。
    final repository = ref.read(menuRepositoryProvider);
    final storeId = ref.read(storeIdProvider);
    final logger = ref.read(appLoggerProvider);
    try {
      final savedId = menuId == null
          ? await repository.addMenu(storeId: storeId, menu: menu)
          : await repository
                .updateMenu(storeId: storeId, menuId: menuId, menu: menu)
                .then((_) => menuId);
      if (ref.mounted) state = const AsyncData(null);
      return savedId;
    } on Object catch (error, stackTrace) {
      // リポジトリは WriteException に変えて投げるが、それ以外の失敗でも処理中のまま
      // 止まらないよう、すべて捕まえてドメインのエラーにする（通信の失敗として扱う）。
      final writeError = mapFirestoreWriteError(error);
      logger.error(
        menuId == null ? 'メニューを追加できませんでした' : 'メニュー $menuId を保存できませんでした',
        error: writeError.cause ?? writeError,
        stackTrace: stackTrace,
      );
      if (ref.mounted) state = AsyncError(writeError, stackTrace);
      return null;
    }
  }
}
