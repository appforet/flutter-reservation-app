import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';

/// 開始時刻が [startAt] の予約を、お客さんがキャンセルできる期限（#112 要件 12）。
///
/// 予約日（日本時間）の前日の [deadlineHour] 時（キャンセル受付期限。12・15・18・21・24）。
/// この時刻より前ならキャンセルできる。24 は予約日の 0:00（前日 23:59 まで）。
/// セキュリティルールも、同じ設定の値で同じ時刻を確かめる（#112 技術的な決定 2）。
DateTime customerCancelDeadlineOf(
  DateTime startAt, {
  required int deadlineHour,
}) => JstDate.fromInstant(startAt)
    .at(const JstTime(0, 0))
    // 日本には夏時間がないので、予約日の 0:00 から時間を引けば前日の時刻になる。
    .subtract(Duration(hours: 24 - deadlineHour));

/// お客さんの画面に出す、キャンセルできる最後の分（期限の 1 分前）。期限の時刻
/// ちょうどにはキャンセルできないので、「前日 17:59 まで」のように書く（#112 要件 21）。
DateTime customerCancelLastMinuteOf(
  DateTime startAt, {
  required int deadlineHour,
}) => customerCancelDeadlineOf(
  startAt,
  deadlineHour: deadlineHour,
).subtract(const Duration(minutes: 1));

/// [by] の役割の人が [reservation] をキャンセルできる期限（この時刻より前ならできる）。
///
/// お客さんは予約日の前日の [customerDeadlineHour] 時（#112 要件 12）、スタッフは
/// 開始時刻（要件 46。設定によらない）。セキュリティルールも同じ時刻で確かめる。
DateTime cancelDeadlineOf(
  Reservation reservation, {
  required CancelledBy by,
  required int customerDeadlineHour,
}) => switch (by) {
  CancelledBy.customer => customerCancelDeadlineOf(
    reservation.startAt,
    deadlineHour: customerDeadlineHour,
  ),
  CancelledBy.staff => reservation.startAt,
};

/// [now] の時点で、期限が [deadline] の [reservation] をキャンセルできるか。
/// 予約済みで、期限より前のもの。
bool canCancelBefore(
  Reservation reservation, {
  required DateTime deadline,
  required DateTime now,
}) => reservation.status == ReservationStatus.booked && now.isBefore(deadline);

/// お客さんが [now] の時点で [reservation] をキャンセルできるか（#112 要件 12）。
/// 予約済みで、予約日の前日の [deadlineHour] 時（日本時間）より前のもの。
bool canCustomerCancel(
  Reservation reservation, {
  required DateTime now,
  required int deadlineHour,
}) => canCancelBefore(
  reservation,
  deadline: customerCancelDeadlineOf(
    reservation.startAt,
    deadlineHour: deadlineHour,
  ),
  now: now,
);

/// スタッフが [now] の時点で [reservation] をキャンセルできるか（要件 46）。
/// 「これからの予約」（予約済みで、開始時刻が現在時刻より後）なら、当日でもできる。
bool canStaffCancel(Reservation reservation, {required DateTime now}) =>
    canCancelBefore(reservation, deadline: reservation.startAt, now: now);

/// 期限の近くとみなす幅。ルールは書き込みが届いた時点のサーバーの時刻で期限を
/// 確かめるので、端末の時刻とは、書き込みのタイムアウト（15 秒）と端末の時計の
/// ずれのぶんだけ食い違う。その幅を見込んだもの。
const cancelDeadlineMargin = Duration(minutes: 1);

/// [now] の時点で、期限 [deadline] が近いか（期限まで [cancelDeadlineMargin] 以内か、
/// もう過ぎている）。
///
/// 期限の近くでルールに拒否された（permission-denied）キャンセルは、認証の失効
/// （要件 63）ではなく、期限を過ぎたための失敗（要件 59）として扱う。
bool isNearCancelDeadline({
  required DateTime deadline,
  required DateTime now,
}) => !now.add(cancelDeadlineMargin).isBefore(deadline);
