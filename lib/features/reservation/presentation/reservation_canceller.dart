import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/write_state.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/features/reservation/domain/cancellation_deadline.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reservation_canceller.g.dart';

/// [by] の役割の人のキャンセルの状態（技術的な決定 26）。処理中は [AsyncLoading]、
/// 失敗は [WriteException] の [AsyncError]。お客さんの予約一覧（`customer`）と
/// スタッフの予約一覧（`staff`）で、一度に 1 件だけキャンセルする。
@riverpod
class ReservationCanceller extends _$ReservationCanceller {
  @override
  FutureOr<void> build(CancelledBy by) {}

  /// [reservation] を [by] の役割でキャンセルし（`cancelledBy` に [by] を書く）、
  /// その結果を返す。スタッフがキャンセルしても、お客さんへの通知は送らない（要件 47）。
  ///
  /// 成功は [AsyncData]、失敗は [WriteException] の [AsyncError]。何もしなかったときは
  /// `null` を返す（処理中の二度目と、確認のダイアログを開いている間に期限を過ぎたとき。
  /// 期限はお客さんが予約日の 0:00、スタッフが開始時刻で、ルールも同じ時刻で拒否する）。
  ///
  /// 期限の近くでルールに拒否された（permission-denied で、認証の失効に変えられた）
  /// ときは、書き込みが届いた時点で期限を過ぎていたためとみなし、通信の失敗にして返す。
  /// 画面はログイン画面に戻さず、「保存できませんでした。…」を出す（要件 59・63）。
  ///
  /// 画面は、[state] を読み直さずに、返した結果で表示を決める。何もしなかったときに、
  /// 前のキャンセルの失敗が [state] に残っていても、それを出さないため。
  Future<AsyncValue<void>?> cancel(Reservation reservation) async {
    if (state.isLoading) return null;
    final clock = ref.read(clockProvider);
    if (!canCancel(reservation, by: by, now: clock.now())) return null;
    state = const AsyncLoading();
    // 書き込みの間に画面が閉じて、provider が破棄されることがあるので、先に取り出しておく。
    final repository = ref.read(reservationRepositoryProvider);
    final storeId = ref.read(storeIdProvider);
    var result = await runWriteForState(
      logger: ref.read(appLoggerProvider),
      failureMessage: '予約 ${reservation.id} を ${by.name} としてキャンセルできませんでした',
      write: () => repository.cancelReservation(
        storeId: storeId,
        reservationId: reservation.id,
        cancelledBy: by,
      ),
    );
    if (result case AsyncError(
      error: WriteSessionExpiredException(:final cause),
      :final stackTrace,
    ) when isNearCancelDeadline(reservation, by: by, now: clock.now())) {
      result = AsyncError(WriteNetworkException(cause), stackTrace);
    }
    if (ref.mounted) state = result;
    return result;
  }
}
