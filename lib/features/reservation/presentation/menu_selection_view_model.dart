import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'menu_selection_view_model.freezed.dart';
part 'menu_selection_view_model.g.dart';

/// メニュー選択の画面（`MenuSelectionPage`）に出す値。
@freezed
abstract class MenuSelectionUiState with _$MenuSelectionUiState {
  const factory MenuSelectionUiState({
    /// 公開中のメニュー（追加した順）。
    required List<Menu> menus,

    /// 選んでいるメニュー（予約の流れで選んだ ID の、今の公開中のメニュー）。
    ///
    /// 選んだあとにメニューが非公開になったときは、選んでいないことにする（`null`）。
    /// 予約が完了した流れ（完了画面から戻ったとき）のメニューも、選んでいないことにする。
    required Menu? selected,
  }) = _MenuSelectionUiState;
}

/// メニュー選択の ViewModel（#202 要件 1〜3）。公開中のメニューと、予約の流れ（画面を
/// またぐ状態の [ReservationFlow]）で選んでいるメニューを持つ。
///
/// 予約の流れをやり直すか、`?menuId=` のメニューで進むかは、画面の積み重ね
/// （`ModalRoute`）を見て、画面が決める。
@riverpod
class MenuSelectionViewModel extends _$MenuSelectionViewModel {
  @override
  AsyncValue<MenuSelectionUiState> build() {
    final draft = ref.watch(reservationFlowProvider);
    final selectedId = draft.completed ? null : draft.menu?.id;
    return ref
        .watch(publishedMenusProvider)
        .whenData(
          (menus) => MenuSelectionUiState(
            menus: menus,
            selected: selectedId == null
                ? null
                : menus.where((menu) => menu.id == selectedId).firstOrNull,
          ),
        );
  }

  /// 公開中のメニューを読み直す（「再試行」）。
  void retryMenus() => ref.invalidate(publishedMenusProvider);

  /// 予約の流れを最初からやり直す（要件 29）。
  void restartFlow() => ref.invalidate(reservationFlowProvider);

  /// [menu] を選ぶ。別のメニューにしたときは、選んでいた日時を外す（要件 28）。
  void selectMenu(Menu menu) =>
      ref.read(reservationFlowProvider.notifier).selectMenu(menu);

  /// 前に選んでいたメニュー・日時は残さず、公開中のメニューのうち ID が [menuId] の
  /// メニューで、予約の流れを始める（`?menuId=`、要件 66、技術的な決定 25）。
  ///
  /// 始めたら `true`。見つからない・非公開のときは何もせず `false`。公開中のメニューが
  /// まだ届いていないときは何もせず `null`（届いたら、画面がもう一度呼ぶ）。
  bool? startWith(String menuId) {
    final menus = ref.read(publishedMenusProvider);
    if (!menus.hasValue) return null;
    final menu = menus.requireValue.where((menu) => menu.id == menuId);
    if (menu.isEmpty) return false;
    restartFlow();
    selectMenu(menu.first);
    return true;
  }
}
