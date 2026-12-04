import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reservation_complete_view_model.freezed.dart';
part 'reservation_complete_view_model.g.dart';

/// 完了の画面（`ReservationCompletePage`）に出す値。
@freezed
abstract class ReservationCompleteUiState with _$ReservationCompleteUiState {
  const factory ReservationCompleteUiState({
    /// 予約したメニュー。
    required Menu menu,

    /// 予約した開始時刻（UTC）。
    required DateTime startAt,

    /// 予約の内容の日時に年を付けるか（予約日の年が今年と違うとき。#33 要件 26）。
    required bool showsYear,
  }) = _ReservationCompleteUiState;
}

/// 完了の ViewModel（#202 要件 1〜3）。予約の流れ（画面をまたぐ状態）から、完了した
/// 予約の内容を読む。
///
/// 予約の流れにメニューと日時がないときは `null`（経路の redirect でメニュー選択に戻す）。
@riverpod
class ReservationCompleteViewModel extends _$ReservationCompleteViewModel {
  @override
  ReservationCompleteUiState? build() {
    final draft = ref.watch(reservationFlowProvider);
    final menu = draft.menu;
    final startAt = draft.startAt;
    if (menu == null || startAt == null) return null;
    final thisYear = JstDate.fromInstant(ref.watch(clockProvider).now()).year;
    return ReservationCompleteUiState(
      menu: menu,
      startAt: startAt,
      showsYear: JstDate.fromInstant(startAt).year != thisYear,
    );
  }
}
