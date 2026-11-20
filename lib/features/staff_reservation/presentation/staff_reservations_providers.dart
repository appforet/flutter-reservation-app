import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/firebase/write_state.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/cancellation_deadline.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'staff_reservations_providers.g.dart';

/// スタッフの予約一覧で選んでいる日付（日本時間）。最初は今日（要件 44）。
///
/// 画面を閉じると破棄されるので、次に開いたときはまた今日から始まる。
@riverpod
class StaffSelectedDate extends _$StaffSelectedDate {
  @override
  JstDate build() => JstDate.fromInstant(ref.read(clockProvider).now());

  /// [date] の日に切り替える。
  // 画面の操作（日付を選ぶ）に当たるので、setter ではなくメソッドにする。
  // ignore: use_setters_to_change_properties
  void select(JstDate date) => state = date;

  /// [days] 日ずらす（「‹」は -1、「›」は 1）。
  void move(int days) => state = state.addDays(days);
}

/// 開始時刻が [date] の日の予約（キャンセル済みも含む）。開始時刻の早い順
/// （要件 44・45）。
@Riverpod(retry: noRetry)
Stream<List<Reservation>> staffReservationsOn(Ref ref, JstDate date) => ref
    .watch(reservationRepositoryProvider)
    .watchReservationsOn(storeId: ref.watch(storeIdProvider), date: date);

/// スタッフのキャンセルの状態（技術的な決定 26）。処理中は [AsyncLoading]、失敗は
/// `WriteException` の [AsyncError]。予約一覧の画面で、一度に 1 件だけキャンセルする。
@riverpod
class StaffReservationCanceller extends _$StaffReservationCanceller {
  @override
  FutureOr<void> build() {}

  /// [reservation] をスタッフとしてキャンセルし（`cancelledBy: staff`）、その結果を返す。
  /// お客さんへの通知は送らない（要件 47）。
  ///
  /// 成功は [AsyncData]、失敗は `WriteException` の [AsyncError]。何もしなかったときは
  /// `null` を返す（処理中の二度目と、確認のダイアログを開いている間に開始時刻を
  /// 過ぎたとき。後者はルールにも拒否される、要件 46）。
  ///
  /// 画面は、[state] を読み直さずに、返した結果で表示を決める（お客さんのキャンセルと同じ）。
  Future<AsyncValue<void>?> cancel(Reservation reservation) async {
    if (state.isLoading) return null;
    if (!canStaffCancel(reservation, now: ref.read(clockProvider).now())) {
      return null;
    }
    state = const AsyncLoading();
    // 書き込みの間に画面が閉じて、provider が破棄されることがあるので、先に取り出しておく。
    final repository = ref.read(reservationRepositoryProvider);
    final storeId = ref.read(storeIdProvider);
    final result = await runWriteForState(
      logger: ref.read(appLoggerProvider),
      failureMessage: '予約 ${reservation.id} をスタッフとしてキャンセルできませんでした',
      write: () => repository.cancelReservation(
        storeId: storeId,
        reservationId: reservation.id,
        cancelledBy: CancelledBy.staff,
      ),
    );
    if (ref.mounted) state = result;
    return result;
  }
}
