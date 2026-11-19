import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

/// 設定の変更が、予約済みの予約にかかるかの判定（要件 53）。
///
/// 予約の占有する時間は、開始時刻から終了時刻の直前まで（終了時刻ちょうどは含まない）。
/// 予約は自動ではキャンセルも変更もしない（要件 52）ので、ここでは数えるだけである。

/// [reservation] の占有する時間が、[hours] の営業時間の外・定休日に一部でもかかるか。
///
/// 予約の開始日の営業時間で判定する。日をまたぐ予約は、開始日の終了時刻を
/// 超えるので、かかるとする。
bool isOutsideBusinessHours(Reservation reservation, BusinessHours hours) {
  final date = JstDate.fromInstant(reservation.startAt);
  final day = hours.of(date);
  if (day == null) return true;
  return reservation.startAt.isBefore(date.at(day.openTime)) ||
      reservation.endAt.isAfter(date.at(day.closeTime));
}

/// [reservation] の占有する時間が、休業日 [date]（日本時間の 0:00〜翌日 0:00）に一部でもかかるか。
bool isOnClosedDate(Reservation reservation, JstDate date) {
  const midnight = JstTime(0, 0);
  return reservation.startAt.isBefore(date.addDays(1).at(midnight)) &&
      reservation.endAt.isAfter(date.at(midnight));
}

/// 営業時間を [before] から [after] に変えると、新しく営業時間の外・定休日にかかる
/// 「これからの予約」（予約済みで、開始時刻が [now] より後）の件数。
///
/// 変更の前からかかっていた予約は、この変更の対象ではないので数えない。
int countAffectedByBusinessHoursChange(
  Iterable<Reservation> reservations, {
  required BusinessHours before,
  required BusinessHours after,
  required DateTime now,
}) => reservations
    .where(
      (reservation) =>
          _isUpcomingBooked(reservation, now) &&
          isOutsideBusinessHours(reservation, after) &&
          !isOutsideBusinessHours(reservation, before),
    )
    .length;

/// [date] を休業日にすると、その日にかかる「これからの予約」（予約済みで、開始時刻が
/// [now] より後）の件数。
int countAffectedByClosedDate(
  Iterable<Reservation> reservations, {
  required JstDate date,
  required DateTime now,
}) => reservations
    .where(
      (reservation) =>
          _isUpcomingBooked(reservation, now) &&
          isOnClosedDate(reservation, date),
    )
    .length;

/// 「これからの予約」か。予約済みで、開始時刻が [now] より後（もう始まった予約は過去として扱う）。
bool _isUpcomingBooked(Reservation reservation, DateTime now) =>
    reservation.status == ReservationStatus.booked &&
    reservation.startAt.isAfter(now);
