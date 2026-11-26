import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';

/// [reservations] のうち、予約済みの予約（来店済みを含む）の件数。キャンセル済みは
/// 数えない（#87 要件 29、L13）。
///
/// スタッフの予約一覧の日ごとの件数と「予約 N件」に使う。どの範囲の予約を渡すか
/// （その日・その週）は、呼ぶ側が決める。
int bookedReservationCount(Iterable<Reservation> reservations) => reservations
    .where((reservation) => reservation.status == ReservationStatus.booked)
    .length;

/// [date] を含む週の 7 日（日本時間の月曜〜日曜、L13）。
List<JstDate> reservationWeekOf(JstDate date) {
  final monday = date.addDays(DateTime.monday - date.weekday);
  return [for (var i = 0; i < DateTime.daysPerWeek; i++) monday.addDays(i)];
}
