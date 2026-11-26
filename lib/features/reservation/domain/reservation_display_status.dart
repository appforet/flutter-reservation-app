import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/upcoming_limit.dart';

/// 予約の画面での表示（要件 21・22、L7・L14）。予約の状態（データ）ではない。
///
/// 予約済みの予約は、[isUpcoming] の判定で「これからの予約」か「来店済み」の
/// どちらか一方になる（開始時刻ちょうどは来店済み）。画面は時刻を比べず、
/// [reservationDisplayStatusOf] の結果だけで表示を決める（技術的な決定 6）。
enum ReservationDisplayStatus {
  /// これからの予約（予約済みで、開始時刻が現在時刻より後）。画面では「予約確定」。
  upcoming,

  /// 来店済み（予約済みで、開始時刻が現在時刻と同じか、それより前）。
  visited,

  /// キャンセル済み。画面では「キャンセル」。
  cancelled,
}

/// [reservation] の、[now] の時点の画面での表示。
ReservationDisplayStatus reservationDisplayStatusOf(
  Reservation reservation, {
  required DateTime now,
}) => switch (reservation.status) {
  ReservationStatus.cancelled => ReservationDisplayStatus.cancelled,
  ReservationStatus.booked when isUpcoming(reservation, now: now) =>
    ReservationDisplayStatus.upcoming,
  ReservationStatus.booked => ReservationDisplayStatus.visited,
};
