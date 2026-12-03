import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/staff_reservations_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_display_status_badge.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// スタッフの予約のカードの 1 行。開始時刻と終了時刻、縦の線、お名前とメニュー、
/// 状態の印と、その下の [action]（スタッフの予約一覧の「キャンセル」）。
///
/// スタッフの予約一覧の予約のカードと、管理者のホームの「本日のスケジュール」で使う
/// （どちらのデザイン案も同じ形の行）。予約確定（これからの予約）は縦の線を primary に、
/// キャンセル済みは開始時刻とお名前に取り消し線を引く（デザイン案）。
///
/// デザイン案: docs/2-basic-design/design/AdminReservations.dc.html・docs/2-basic-design/design/AdminDashboard.dc.html
class StaffReservationRow extends StatelessWidget {
  const StaffReservationRow({
    required this.reservation,
    required this.status,
    this.statusKey,
    this.action,
    super.key,
  });

  final Reservation reservation;
  final ReservationDisplayStatus status;

  /// 状態の印の Key。
  final Key? statusKey;

  /// 状態の印の下に置く部品。`null` なら置かない。
  final Widget? action;

  /// キャンセル済みの予約の、誰がキャンセルしたか。予約済み・分からないときは `null`。
  String? _cancelledByLabel(AppLocalizations l10n) =>
      switch ((reservation.status, reservation.cancelledBy)) {
        (ReservationStatus.cancelled, CancelledBy.customer) =>
          l10n.staffCancelledByCustomer,
        (ReservationStatus.cancelled, CancelledBy.staff) =>
          l10n.staffCancelledByStaff,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cancelled = status == ReservationDisplayStatus.cancelled;
    final struck = cancelled
        ? const TextStyle(
            decoration: TextDecoration.lineThrough,
            decorationColor: AppColors.sub,
            color: AppColors.sub,
          )
        : const TextStyle(color: AppColors.ink);
    final action = this.action;
    return Padding(
      padding: StaffReservationsSizes.rowPadding,
      child: IntrinsicHeight(
        child: Row(
          spacing: StaffReservationsSizes.rowGap,
          children: [
            SizedBox(
              width: StaffReservationsSizes.timeColumnWidth,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    formatTime(JstTime.fromInstant(reservation.startAt)),
                    style: struck.copyWith(
                      fontSize: StaffReservationsSizes.startTimeFontSize,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    l10n.staffReservationEnd(
                      formatTime(JstTime.fromInstant(reservation.endAt)),
                    ),
                    style: const TextStyle(
                      fontSize: StaffReservationsSizes.endTimeFontSize,
                      color: AppColors.sub,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: StaffReservationsSizes.barWidth,
              decoration: BoxDecoration(
                color: status == ReservationDisplayStatus.upcoming
                    ? AppColors.primary
                    : AppColors.line,
                borderRadius: const BorderRadius.all(
                  Radius.circular(StaffReservationsSizes.barRadius),
                ),
              ),
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: StaffReservationsSizes.textGap,
                children: [
                  if (reservation.customerName.isNotEmpty)
                    Text(
                      l10n.staffReservationCustomerName(
                        reservation.customerName,
                      ),
                      style: struck.copyWith(
                        fontSize: StaffReservationsSizes.customerNameFontSize,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  Text(
                    l10n.staffReservationMenu(
                      reservation.menuName,
                      reservation.durationMinutes,
                    ),
                    style: const TextStyle(
                      fontSize: StaffReservationsSizes.menuFontSize,
                      color: AppColors.sub,
                    ),
                  ),
                  // 誰がキャンセルしたか（今の画面の「キャンセル済み（お客さん）」
                  // などの代わり、#87 要件 11）。分からないときは出さない。
                  if (_cancelledByLabel(l10n) case final cancelledBy?)
                    Text(
                      cancelledBy,
                      style: const TextStyle(
                        fontSize: StaffReservationsSizes.menuFontSize,
                        color: AppColors.sub,
                      ),
                    ),
                ],
              ),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: StaffReservationsSizes.textGap,
              children: [
                ReservationDisplayStatusBadge(key: statusKey, status: status),
                ?action,
              ],
            ),
          ],
        ),
      ),
    );
  }
}
