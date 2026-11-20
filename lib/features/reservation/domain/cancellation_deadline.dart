import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';

/// 開始時刻が [startAt] の予約を、お客さんがキャンセルできる期限（要件 35）。
///
/// 予約日（日本時間）の 0:00。この時刻より前（前日 23:59 まで）ならキャンセルできる。
/// セキュリティルールも同じ時刻で確かめる（技術的な決定 51）。
DateTime customerCancelDeadlineOf(DateTime startAt) =>
    JstDate.fromInstant(startAt).at(const JstTime(0, 0));

/// [by] の役割の人が [reservation] をキャンセルできる期限（この時刻より前ならできる）。
///
/// お客さんは予約日の 0:00（要件 35）、スタッフは開始時刻（要件 46）。
/// セキュリティルールも同じ時刻で確かめる（技術的な決定 51）。
DateTime cancelDeadlineOf(Reservation reservation, {required CancelledBy by}) =>
    switch (by) {
      CancelledBy.customer => customerCancelDeadlineOf(reservation.startAt),
      CancelledBy.staff => reservation.startAt,
    };

/// [by] の役割の人が、[now] の時点で [reservation] をキャンセルできるか。
/// 予約済みで、期限（[cancelDeadlineOf]）より前のもの。
bool canCancel(
  Reservation reservation, {
  required CancelledBy by,
  required DateTime now,
}) =>
    reservation.status == ReservationStatus.booked &&
    now.isBefore(cancelDeadlineOf(reservation, by: by));

/// お客さんが [now] の時点で [reservation] をキャンセルできるか（要件 35）。
/// 予約済みで、予約日の前日まで（日本時間）のもの。
bool canCustomerCancel(Reservation reservation, {required DateTime now}) =>
    canCancel(reservation, by: CancelledBy.customer, now: now);

/// スタッフが [now] の時点で [reservation] をキャンセルできるか（要件 46）。
/// 「これからの予約」（予約済みで、開始時刻が現在時刻より後）なら、当日でもできる。
bool canStaffCancel(Reservation reservation, {required DateTime now}) =>
    canCancel(reservation, by: CancelledBy.staff, now: now);

/// 期限の近くとみなす幅。ルールは書き込みが届いた時点のサーバーの時刻で期限を
/// 確かめるので、端末の時刻とは、書き込みのタイムアウト（15 秒）と端末の時計の
/// ずれのぶんだけ食い違う。その幅を見込んだもの。
const cancelDeadlineMargin = Duration(minutes: 1);

/// [now] の時点で、[reservation] の [by] の役割の期限が近いか（期限まで
/// [cancelDeadlineMargin] 以内か、もう過ぎている）。
///
/// 期限の近くでルールに拒否された（permission-denied）キャンセルは、認証の失効
/// （要件 63）ではなく、期限を過ぎたための失敗（要件 59）として扱う。
bool isNearCancelDeadline(
  Reservation reservation, {
  required CancelledBy by,
  required DateTime now,
}) => !now
    .add(cancelDeadlineMargin)
    .isBefore(cancelDeadlineOf(reservation, by: by));
