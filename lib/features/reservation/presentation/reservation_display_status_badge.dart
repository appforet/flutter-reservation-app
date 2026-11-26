import 'package:flutter/material.dart';
import 'package:reservation_app/core/widgets/app_status_badge.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 予約の印（マイページ・予約詳細・スタッフの予約一覧）。「予約確定」「来店済み」
/// 「キャンセル」（要件 21・22）。
///
/// どれを出すかは、domain の [reservationDisplayStatusOf] で決めたものを受け取る
/// （画面で時刻を比べない、技術的な決定 6）。
class ReservationDisplayStatusBadge extends StatelessWidget {
  const ReservationDisplayStatusBadge({required this.status, super.key});

  final ReservationDisplayStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppStatusBadge(
      label: reservationDisplayStatusLabelOf(l10n, status),
      tone: switch (status) {
        ReservationDisplayStatus.upcoming => AppBadgeTone.positive,
        ReservationDisplayStatus.visited ||
        ReservationDisplayStatus.cancelled => AppBadgeTone.neutral,
      },
    );
  }
}

/// [status] の画面での表示の名前。「予約確定」「来店済み」「キャンセル」（要件 21・22）。
/// 印と、スタッフの予約一覧の絞り込みの文言で使う。
String reservationDisplayStatusLabelOf(
  AppLocalizations l10n,
  ReservationDisplayStatus status,
) => switch (status) {
  ReservationDisplayStatus.upcoming => l10n.upcomingBadge,
  ReservationDisplayStatus.visited => l10n.visitedBadge,
  ReservationDisplayStatus.cancelled => l10n.cancelledDisplayBadge,
};
