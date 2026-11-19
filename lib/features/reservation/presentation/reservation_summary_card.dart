import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_view.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_format.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 予約の内容のカードの Key（文言の変更で壊れないもの）。
abstract final class ReservationSummaryKeys {
  static const menuName = Key('reservationSummary.menuName');
  static const duration = Key('reservationSummary.duration');
  static const date = Key('reservationSummary.date');
  static const timeRange = Key('reservationSummary.timeRange');
  static const price = Key('reservationSummary.price');
}

/// 予約の内容（内容の確認・完了、#33 要件 26）。
///
/// 上にメニューの画像と名前・所要時間、その下に日時（日付と開始〜終了）と料金を出す。
class ReservationSummaryCard extends StatelessWidget {
  const ReservationSummaryCard({
    required this.menu,
    required this.startAt,
    super.key,
  });

  final Menu menu;

  /// 開始時刻（UTC）。
  final DateTime startAt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      label: l10n.reservationContentLabel,
      child: Card.outlined(
        margin: EdgeInsets.zero,
        color: colors.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                spacing: 14,
                children: [
                  MenuImageView(
                    image: menu.image,
                    width: 96,
                    borderRadius: const BorderRadius.all(Radius.circular(14)),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        Text(
                          menu.name,
                          key: ReservationSummaryKeys.menuName,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        _DurationChip(
                          label: l10n.menuDuration(menu.durationMinutes),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _Row(
              icon: Icons.calendar_today_outlined,
              label: l10n.reservationDateTimeLabel,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    l10n.yearMonthDayWeekdayOf(JstDate.fromInstant(startAt)),
                    key: ReservationSummaryKeys.date,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    l10n.timeRangeOf(startAt, menu.durationMinutes),
                    key: ReservationSummaryKeys.timeRange,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                      color: AppTheme.price,
                    ),
                  ),
                ],
              ),
            ),
            _Row(
              icon: Icons.payments_outlined,
              label: l10n.reservationPriceLabel,
              child: Text(
                l10n.menuPrice(menu.priceYen),
                key: ReservationSummaryKeys.price,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 所要時間の印（時計のアイコンと「60分」）。
class _DurationChip extends StatelessWidget {
  const _DurationChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 2, 10, 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            const Icon(Icons.schedule, size: 15),
            Text(
              label,
              key: ReservationSummaryKeys.duration,
              style: const TextStyle(fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

/// 項目の名前（アイコンと「日時」「料金」）と中身の 1 行。
class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.child});

  final IconData icon;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          SizedBox(
            width: 64,
            child: Row(
              spacing: 6,
              children: [
                Icon(icon, size: 18, color: colors.onSurfaceVariant),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}
