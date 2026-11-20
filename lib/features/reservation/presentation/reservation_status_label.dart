import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 予約の状態の印の文言（要件 41）。「予約済み」「キャンセル済み（お客さん）」
/// 「キャンセル済み（スタッフ）」。誰がキャンセルしたかが分からないときは「キャンセル済み」。
/// お客さんの予約一覧とスタッフの予約一覧の両方で使う。
String statusLabelOf(AppLocalizations l10n, Reservation reservation) =>
    switch ((reservation.status, reservation.cancelledBy)) {
      (ReservationStatus.booked, _) => l10n.bookedBadge,
      (ReservationStatus.cancelled, CancelledBy.customer) =>
        l10n.cancelledByCustomerBadge,
      (ReservationStatus.cancelled, CancelledBy.staff) =>
        l10n.cancelledByStaffBadge,
      (ReservationStatus.cancelled, null) => l10n.cancelledBadge,
    };
