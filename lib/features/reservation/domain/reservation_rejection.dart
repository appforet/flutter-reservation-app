/// 確定の時点でアプリが確かめて、予約を作らなかった理由（技術的な決定 7）。
///
/// 「翌日から 30 日先まで」「同時に 3 件まで」はセキュリティルールでは保証しないので、
/// 確定する直前にアプリが確かめる。
sealed class ReservationRejection implements Exception {
  const ReservationRejection();
}

/// 選んだ日時が、予約できる期間の外になった（内容の確認を開いたまま
/// 日本時間の 0:00 を過ぎ、選んだ日が当日になったなど。要件 18）。
final class OutsideBookingPeriodRejection extends ReservationRejection {
  const OutsideBookingPeriodRejection();
}

/// これからの予約が、同時に持てる数（3 件）に達している（要件 21）。
final class UpcomingLimitRejection extends ReservationRejection {
  const UpcomingLimitRejection();
}
