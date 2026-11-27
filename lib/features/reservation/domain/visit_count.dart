import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';

/// [reservations]（1 人のお客さんの予約）の、[now] の時点の来店の回数（要件 33）。
///
/// 来店済み（予約済みで、開始時刻が今と同じか前。[reservationDisplayStatusOf]）の
/// 件数。キャンセル済みとこれからの予約は数えない。画面は時刻を比べず、この関数の
/// 結果だけを出す（技術的な決定 7）。
int visitCountOf(
  Iterable<Reservation> reservations, {
  required DateTime now,
}) => reservations
    .where(
      (reservation) =>
          reservationDisplayStatusOf(reservation, now: now) ==
          ReservationDisplayStatus.visited,
    )
    .length;
