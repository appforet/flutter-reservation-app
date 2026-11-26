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

/// [reservations] のうち、日本時間の今日（[now] の日付）に開始する予約済みの
/// 予約（来店済みを含む）の件数。キャンセル済みは数えない（#87 要件 29、L13。
/// 管理者のホームの「本日の予約」）。
///
/// [now] は、呼ぶ側が時計（`Clock`）から 1 回だけ読んで渡す（件数・状態の印・空きの
/// 枠数を同じ時刻で求めるため。[reservationWeekOf] の週の境目も同じ）。
int todayBookedReservationCount({
  required DateTime now,
  required Iterable<Reservation> reservations,
}) {
  final today = JstDate.fromInstant(now);
  return bookedReservationCount(
    reservations.where(
      (reservation) => JstDate.fromInstant(reservation.startAt) == today,
    ),
  );
}

/// [reservations] のうち、日本時間で今日（[now] の日付）を含む週の月曜 0:00 から
/// 次の月曜 0:00 より前までに開始する予約済みの予約（来店済みを含む）の件数。
/// キャンセル済みは数えない（#87 要件 29、L13。管理者のホームの
/// 「今週の予約」）。
int thisWeekBookedReservationCount({
  required DateTime now,
  required Iterable<Reservation> reservations,
}) {
  final week = reservationWeekOf(JstDate.fromInstant(now)).toSet();
  return bookedReservationCount(
    reservations.where(
      (reservation) => week.contains(JstDate.fromInstant(reservation.startAt)),
    ),
  );
}
