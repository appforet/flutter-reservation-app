import 'package:reservation_app/features/reservation/domain/reservation.dart';

/// 1 人のお客さんが持てる「これからの予約」の数（要件 21）。
const maxUpcomingReservations = 3;

/// [reservation] が [now] の時点で「これからの予約」か。予約済みで、開始時刻が
/// 現在時刻より後のもの。キャンセル済みと、開始時刻を過ぎたものは入らない。
bool isUpcoming(Reservation reservation, {required DateTime now}) =>
    reservation.status == ReservationStatus.booked &&
    reservation.startAt.isAfter(now);

/// [reservations]（1 人のお客さんの予約）の「これからの予約」が、同時に持てる数に
/// 達しているか（要件 21）。達していれば、もう予約させない。
bool hasReachedUpcomingLimit(
  Iterable<Reservation> reservations, {
  required DateTime now,
}) =>
    reservations
        .where((reservation) => isUpcoming(reservation, now: now))
        .length >=
    maxUpcomingReservations;
