import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 予約の内容のカードの Key（文言の変更で壊れないもの）。
abstract final class ReservationSummaryKeys {
  static const dateTime = Key('reservationSummary.dateTime');
  static const menuName = Key('reservationSummary.menuName');
  static const price = Key('reservationSummary.price');
  static const customerName = Key('reservationSummary.customerName');
}

/// 予約の内容（内容の確認・完了、#33 要件 26）。
///
/// 日時（「11月24日（火）12:00〜13:00」）とメニュー（「全身整体コース（60分）」）を
/// 出し、内容の確認では料金とお名前も出す（[showPrice]・[customerName]）。
///
/// デザイン案: docs/design/BookConfirm.dc.html の `section` と
/// docs/design/BookDone.dc.html の予約の内容（`padding:4px 16px;border-radius:16px`）
class ReservationSummaryCard extends StatelessWidget {
  const ReservationSummaryCard({
    required this.menu,
    required this.startAt,
    this.showPrice = false,
    this.customerName,
    super.key,
  });

  final Menu menu;

  /// 開始時刻（UTC）。
  final DateTime startAt;

  /// 料金の行を出すか。
  final bool showPrice;

  /// お名前。`null` か空なら、お名前の行を出さない。
  final String? customerName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = customerName;
    final rows = [
      _Row(
        icon: AppIconGlyph.calendar,
        label: l10n.reservationDateTimeLabel,
        value: l10n.reservationDateTimeValue(
          l10n.monthDayWeekdayOf(JstDate.fromInstant(startAt)),
          l10n.timeRangeOf(startAt, menu.durationMinutes),
        ),
        valueKey: ReservationSummaryKeys.dateTime,
      ),
      _Row(
        icon: AppIconGlyph.list,
        label: l10n.reservationMenuLabel,
        value: l10n.menuNameWithDuration(
          menu.name,
          l10n.menuDuration(menu.durationMinutes),
        ),
        valueKey: ReservationSummaryKeys.menuName,
      ),
      if (showPrice)
        _Row(
          icon: AppIconGlyph.yen,
          label: l10n.reservationPriceLabel,
          value: l10n.reservationPriceValue(menu.priceYen),
          valueKey: ReservationSummaryKeys.price,
        ),
      if (name != null && name.isNotEmpty)
        _Row(
          icon: AppIconGlyph.person,
          label: l10n.reservationNameLabel,
          value: l10n.customerNameWithHonorific(name),
          valueKey: ReservationSummaryKeys.customerName,
        ),
    ];
    return Container(
      width: double.infinity,
      padding: AppSizes.summaryCardPadding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(AppSizes.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, row) in rows.indexed) ...[
            if (index > 0) const Divider(height: 1, color: AppColors.line),
            row,
          ],
        ],
      ),
    );
  }
}

/// アイコン・項目の名前・値の 1 行。
class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.value,
    required this.valueKey,
  });

  final AppIconGlyph icon;
  final String label;
  final String value;
  final Key valueKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: AppSizes.summaryRowVerticalPadding,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSizes.summaryRowGap,
        children: [
          AppIcon(icon, size: AppSizes.smallIconSize, color: AppColors.pd),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: AppSizes.summaryLabelFontSize,
                      color: AppColors.sub,
                    ),
                  ),
                  Text(
                    value,
                    key: valueKey,
                    style: const TextStyle(
                      fontSize: AppSizes.summaryValueFontSize,
                      height: AppSizes.summaryValueLineHeight,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
