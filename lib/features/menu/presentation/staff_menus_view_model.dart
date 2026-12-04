import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'staff_menus_view_model.freezed.dart';
part 'staff_menus_view_model.g.dart';

/// メニュー管理の画面（`StaffMenusPage`）に出す値。
@freezed
abstract class StaffMenusUiState with _$StaffMenusUiState {
  const factory StaffMenusUiState({
    /// メニューの一覧（非公開のものも含め、追加した順。要件 55・56）の読み込みの状態。
    /// 「新しいメニューを登録」は、読み込めなかったときも出すので、一覧だけを
    /// 読み込み中・失敗にする。
    required AsyncValue<List<Menu>> menus,
  }) = _StaffMenusUiState;
}

/// メニュー管理の ViewModel（#202 要件 1〜3）。表示する値（[StaffMenusUiState]）と、
/// 画面から呼ぶ操作を持つ。
@riverpod
class StaffMenusViewModel extends _$StaffMenusViewModel {
  @override
  StaffMenusUiState build() =>
      StaffMenusUiState(menus: ref.watch(staffMenusProvider));

  /// メニューの一覧を読み直す（「再試行」）。
  void retry() => ref.invalidate(staffMenusProvider);
}
