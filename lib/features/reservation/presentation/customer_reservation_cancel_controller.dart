import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/features/reservation/application/reservation_service.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'customer_reservation_cancel_controller.g.dart';

/// お客さんの予約一覧のキャンセルの状態（技術的な決定 26）。処理中は [AsyncLoading]、
/// 失敗は [WriteException] の [AsyncError]。一度に 1 件だけキャンセルする。
/// 期限の確かめと書き込みは [ReservationService] が行う。
@riverpod
class CustomerReservationCancelController
    extends _$CustomerReservationCancelController {
  @override
  FutureOr<void> build() {}

  /// [reservation] をお客さんとしてキャンセルし、その結果を返す（要件 35・36）。
  ///
  /// 成功は [AsyncData]、失敗は [WriteException] の [AsyncError]。何もしなかったときは
  /// `null` を返す（処理中の二度目と、確認のダイアログを開いている間に期限を過ぎたとき）。
  ///
  /// 画面は、[state] を読み直さずに、返した結果で表示を決める。何もしなかったときに、
  /// 前のキャンセルの失敗が [state] に残っていても、それを出さないため。
  Future<AsyncValue<void>?> cancel(Reservation reservation) async {
    if (state.isLoading) return null;
    final previous = state;
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () => ref
          .read(reservationServiceProvider)
          .cancelReservation(reservation, by: CancelledBy.customer),
    );
    if (result case AsyncData(value: false)) {
      // 期限を過ぎていて、何も書いていない。前の状態に戻す。
      if (ref.mounted) state = previous;
      return null;
    }
    final outcome = switch (result) {
      AsyncError(:final error, :final stackTrace) => AsyncError<void>(
        error,
        stackTrace,
      ),
      _ => const AsyncData<void>(null),
    };
    if (ref.mounted) state = outcome;
    return outcome;
  }
}
