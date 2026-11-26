import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/write_state.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_input.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'menu_admin_providers.g.dart';

/// スタッフのメニュー管理の一覧（非公開のものも含め、追加した順。要件 55・56）。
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

  /// [menuId] のメニューを [menu] の内容で保存し、その結果を返す（成功は [AsyncData]、
  /// 失敗は [WriteException] の [AsyncError]）。[isNew] なら追加（すでにあれば
  /// 書き換え）、そうでなければ編集。処理中の二度目は、何もせず `null` を返す。
  ///
  /// 保存の間に画面を離れると、この provider は破棄されて状態は残らない。そのため、
  /// 失敗の表示は、呼び出し元が返した結果で行う（#87 要件 36）。
  Future<AsyncValue<void>?> save({
    required String menuId,
    required bool isNew,
    required MenuInput menu,
  }) async {
    if (state.isLoading) return null;
    state = const AsyncLoading();
    // 書き込みの間に画面が閉じて、provider が破棄されることがあるので、先に取り出しておく。
    final repository = ref.read(menuRepositoryProvider);
    final storeId = ref.read(storeIdProvider);
    final result = await runWriteForState(
      logger: ref.read(appLoggerProvider),
      failureMessage: isNew
          ? 'メニュー $menuId を追加できませんでした'
          : 'メニュー $menuId を保存できませんでした',
      write: () => isNew
          ? repository.addMenu(storeId: storeId, menuId: menuId, menu: menu)
          : repository.updateMenu(storeId: storeId, menuId: menuId, menu: menu),
    );
    if (ref.mounted) state = result;
    return result;
  }
}

/// メニューの削除の状態（#99）。削除の処理中は [AsyncLoading]、失敗は
/// [WriteException] の [AsyncError]。
@riverpod
class MenuDeleter extends _$MenuDeleter {
  @override
  FutureOr<void> build() {}

  /// [menuId] のメニューを削除し、その結果を返す（成功は [AsyncData]、失敗は
  /// [WriteException] の [AsyncError]）。処理中の二度目は、何もせず `null` を返す。
  ///
  /// 削除の間に画面を離れると、この provider は破棄されて状態は残らない。そのため、
  /// 失敗の表示は、呼び出し元が返した結果で行う。
  Future<AsyncValue<void>?> delete({required String menuId}) async {
    if (state.isLoading) return null;
    state = const AsyncLoading();
    // 書き込みの間に画面が閉じて、provider が破棄されることがあるので、先に取り出しておく。
    final repository = ref.read(menuRepositoryProvider);
    final storeId = ref.read(storeIdProvider);
    final result = await runWriteForState(
      logger: ref.read(appLoggerProvider),
      failureMessage: 'メニュー $menuId を削除できませんでした',
      write: () => repository.deleteMenu(storeId: storeId, menuId: menuId),
    );
    if (ref.mounted) state = result;
    return result;
  }
}
