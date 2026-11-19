import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reservation_flow.freezed.dart';
part 'reservation_flow.g.dart';

/// 予約の流れの途中で選んだ内容。「予約を確定する」を押すまで、Firestore には
/// 何も書かない（要件 27）。
@freezed
abstract class ReservationDraft with _$ReservationDraft {
  const factory ReservationDraft({
    /// メニュー選択で選んだメニュー。
    Menu? menu,

    /// 日時選択で選んだ開始時刻（UTC）。
    DateTime? startAt,

    /// 「予約を確定する」で予約が完了したか。完了したあとは完了画面に
    /// [menu] と [startAt] の予約を出し、内容の確認には戻さない（要件 28）。
    @Default(false) bool completed,
  }) = _ReservationDraft;
}

/// 予約の流れの状態。1 つ前の画面に戻っても、選んだ内容を保持する（要件 28）。
///
/// メモリにだけ持つので、再読み込みすると消える。そのとき 2〜4 の画面は
/// メニュー選択に戻す（要件 67。経路の `redirect` で行う）。
@Riverpod(keepAlive: true)
class ReservationFlow extends _$ReservationFlow {
  @override
  ReservationDraft build() => const ReservationDraft();

  /// メニューを選ぶ。別のメニュー（ID の違うもの）にしたときは、選んでいた日時を外す。
  ///
  /// 同じかどうかは ID で決める。選んでいる間にスタッフが料金などを変えても、
  /// 同じメニューを選び直せば日時は残る（要件 28）。予約が完了したあとは、
  /// 新しい予約の流れにする。
  void selectMenu(Menu menu) {
    final keepsStartAt = !state.completed && state.menu?.id == menu.id;
    state = ReservationDraft(
      menu: menu,
      startAt: keepsStartAt ? state.startAt : null,
    );
  }

  /// 日時を選ぶ。
  void selectStartAt(DateTime startAt) {
    state = state.copyWith(startAt: startAt);
  }

  /// 予約が完了した。
  void complete() {
    state = state.copyWith(completed: true);
  }
}
