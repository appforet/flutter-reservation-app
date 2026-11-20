import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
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
