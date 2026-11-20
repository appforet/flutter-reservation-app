import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/upcoming_limit.dart';

/// 開始時刻が [startAt] の予約を、お客さんがキャンセルできる期限（要件 35）。
///
/// 予約日（日本時間）の 0:00。この時刻より前（前日 23:59 まで）ならキャンセルできる。
/// セキュリティルールも同じ時刻で確かめる（技術的な決定 51）。
DateTime customerCancelDeadlineOf(DateTime startAt) =>
    JstDate.fromInstant(startAt).at(const JstTime(0, 0));

/// お客さんが [now] の時点で [reservation] をキャンセルできるか（要件 35）。
/// 予約済みで、予約日の前日まで（日本時間）のもの。
bool canCustomerCancel(Reservation reservation, {required DateTime now}) =>
    reservation.status == ReservationStatus.booked &&
    now.isBefore(customerCancelDeadlineOf(reservation.startAt));

/// スタッフが [now] の時点で [reservation] をキャンセルできるか（要件 46）。
/// 「これからの予約」（予約済みで、開始時刻が現在時刻より後）なら、当日でもできる。
/// セキュリティルールも、開始時刻より前かで確かめる（技術的な決定 51）。
bool canStaffCancel(Reservation reservation, {required DateTime now}) =>
    isUpcoming(reservation, now: now);
