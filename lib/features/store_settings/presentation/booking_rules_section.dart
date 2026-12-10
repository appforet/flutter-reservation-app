import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncValue;
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_option_sheet.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_list_card.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_page.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 「予約枠の設定」の、予約の決まりの行のカード（#112 要件 1・3〜7）。
///
/// 上から「予約を受け付ける期間」「当日予約の締切」「キャンセル受付期限」の行を出す
/// （「予約枠の間隔」は、「同時に受け付ける人数」と同じカードの [SlotIntervalRow]）。
/// 行を押すと選択肢のボトムシートを開き、選んだら
/// 画面の値だけを変える（保存は画面下部の「保存する」。#281 要件 1）。保存の処理中は、
/// どの行も押せない（#281 要件 15）。読み込み中・失敗は、このカードの場所に出す。
///
/// 値と編集の操作は、画面（`SchedulePage`）から受け取る（#202 要件 9）。
///
/// デザイン案: docs/2-basic-design/design/AdminSchedule.dc.html の「予約枠の設定」の 2 つ目のカード
class BookingRulesSection extends StatefulWidget {
  const BookingRulesSection({
    required this.rules,
    required this.busy,
    required this.onRetry,
    required this.onChanged,
    super.key,
  });

  /// 予約の決まりの設定（画面の今の値）。
  final AsyncValue<BookingRules> rules;

  /// 保存の処理中か（どの行も押せない）。
  final bool busy;

  /// 読み込みの「再試行」。
  final VoidCallback onRetry;

  /// 選んだ値で、画面の値を変える（[EditBookingRules]）。
  final EditBookingRules onChanged;

  @override
  State<BookingRulesSection> createState() => _BookingRulesSectionState();
}

/// 予約の決まりの画面の値を、選んだ項目だけを変える [change] で変える
/// （[BookingRulesSection] と [SlotIntervalRow] で同じにする）。
///
/// [change] は、変える時点の画面の値を受け取る（シートを開いている間に、ほかの端末で
/// ほかの項目が変わっていても、その項目を開いた時点の値で戻さない）。
typedef EditBookingRules =
    void Function(BookingRules Function(BookingRules rules) change);

class _BookingRulesSectionState extends State<BookingRulesSection> {
  /// シートを開いている間か。開いている間の二度押しで、シートを重ねて開かない。
  bool _choosing = false;

  /// 選択肢のシートを開き、選んだら画面の値を変える。
  ///
  /// シートは [current]（開いた時点の値）の [valueOf] で開く。選んだ項目だけを
  /// [apply] で変える（[EditBookingRules]）。
  Future<void> _choose<T>(
    BookingRules current, {
    required String title,
    required List<AppOptionSheetItem<T>> options,
    required T Function(BookingRules rules) valueOf,
    required BookingRules Function(BookingRules rules, T value) apply,
  }) async {
    if (_choosing || widget.busy) return;
    _choosing = true;
    final ({T value})? chosen;
    try {
      chosen = await showAppOptionSheet<T>(
        context,
        title: title,
        selected: valueOf(current),
        options: options,
      );
    } finally {
      _choosing = false;
    }
    if (chosen == null || !mounted) return;
    final value = chosen.value;
    widget.onChanged((rules) => apply(rules, value));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final busy = widget.busy;
    return KeyedSubtree(
      key: ScheduleKeys.bookingRules,
      child: AsyncSection(
        value: widget.rules,
        onRetry: widget.onRetry,
        data: (rules) => ScheduleListCard(
          children: [
            _RuleRow(
              rowKey: ScheduleKeys.bookingDaysAhead,
              valueKey: ScheduleKeys.bookingDaysAheadValue,
              glyph: AppIconGlyph.calendar,
              label: l10n.scheduleBookingDaysAheadLabel,
              value: l10n.bookingDaysAheadOption(rules.bookingDaysAhead),
              enabled: !busy,
              onTap: () => unawaited(
                _choose<int>(
                  rules,
                  title: l10n.scheduleBookingDaysAheadLabel,
                  options: [
                    for (final days in BookingRules.bookingDaysAheadOptions)
                      (
                        value: days,
                        label: l10n.bookingDaysAheadOption(days),
                        key: ScheduleKeys.bookingDaysAheadOption(days),
                      ),
                  ],
                  valueOf: (rules) => rules.bookingDaysAhead,
                  apply: (rules, days) =>
                      rules.copyWith(bookingDaysAhead: days),
                ),
              ),
            ),
            _RuleRow(
              rowKey: ScheduleKeys.sameDayCutoff,
              valueKey: ScheduleKeys.sameDayCutoffValue,
              glyph: AppIconGlyph.clock,
              label: l10n.scheduleSameDayCutoffLabel,
              value: l10n.sameDayCutoffOption(rules.sameDayCutoffHours),
              enabled: !busy,
              onTap: () => unawaited(
                _choose<int?>(
                  rules,
                  title: l10n.scheduleSameDayCutoffLabel,
                  options: [
                    for (final hours in BookingRules.sameDayCutoffHoursOptions)
                      (
                        value: hours,
                        label: l10n.sameDayCutoffOption(hours),
                        key: ScheduleKeys.sameDayCutoffOption(hours),
                      ),
                  ],
                  valueOf: (rules) => rules.sameDayCutoffHours,
                  apply: (rules, hours) =>
                      rules.copyWith(sameDayCutoffHours: hours),
                ),
              ),
            ),
            _RuleRow(
              rowKey: ScheduleKeys.cancelDeadline,
              valueKey: ScheduleKeys.cancelDeadlineValue,
              glyph: AppIconGlyph.close,
              label: l10n.scheduleCancelDeadlineLabel,
              value: l10n.cancelDeadlineOption(
                rules.customerCancelDeadlineHour,
              ),
              enabled: !busy,
              onTap: () => unawaited(
                _choose<int>(
                  rules,
                  title: l10n.scheduleCancelDeadlineLabel,
                  options: [
                    for (final hour
                        in BookingRules.customerCancelDeadlineHourOptions)
                      (
                        value: hour,
                        label: l10n.cancelDeadlineOption(hour),
                        key: ScheduleKeys.cancelDeadlineOption(hour),
                      ),
                  ],
                  valueOf: (rules) => rules.customerCancelDeadlineHour,
                  apply: (rules, hour) =>
                      rules.copyWith(customerCancelDeadlineHour: hour),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 「予約枠の間隔」の行（#126、#112 要件 2・4・7）。名前と補足「時間割の1マスの長さ」、
/// 「30分」「60分」の切り替え（選んでいるものを primary の地）を出す。
///
/// 押すと画面の値だけを変える（保存は画面下部の「保存する」。#281 要件 1）。保存の
/// 処理中は押せない（#281 要件 15）。読み込むまで（読み込み中・失敗）は、
/// どれも選ばれていない、押せない切り替えを出す。読み込み中・失敗と「再試行」は、
/// 同じ設定を読む [BookingRulesSection] の 1 か所だけに出す（#112 要件 6。失敗と
/// 再試行を「予約枠の設定」の中に 2 つ出さない）。読み上げでは、ボタンごとに
/// 「予約枠の間隔、30分、選択中」のように、名前・値・選択の状態を読む。
///
/// 値と編集の操作は、画面（`SchedulePage`）から受け取る（#202 要件 9）。
///
/// デザイン案: docs/2-basic-design/design/AdminSchedule.dc.html の「予約枠の設定」の 1 つ目のカードの
/// 1 行目（`min-height:60px;padding:8px 16px`。デザイン案の「15分」は出さない）
class SlotIntervalRow extends StatelessWidget {
  const SlotIntervalRow({
    required this.rules,
    required this.busy,
    required this.onChanged,
    super.key,
  });

  /// 予約の決まりの設定（[BookingRulesSection] と同じもの）。
  final AsyncValue<BookingRules> rules;

  /// 保存の処理中か（押せない）。
  final bool busy;

  /// 選んだ間隔で、画面の値を変える（[EditBookingRules]）。
  final EditBookingRules onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final value = rules;
    // 読み込むまでは、選ばれていない、押せない切り替えにする。
    final current = AsyncSection.showsData(value) ? value.requireValue : null;
    return KeyedSubtree(
      key: ScheduleKeys.slotInterval,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSizes.scheduleCapacityRowMinHeight,
        ),
        child: Padding(
          padding: AppSizes.listRowPadding,
          child: Row(
            spacing: AppSizes.scheduleRowGap,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSizes.scheduleIntervalLabelGap,
                  children: [
                    Text(
                      l10n.scheduleSlotIntervalLabel,
                      style: const TextStyle(
                        fontSize: AppSizes.listRowFontSize,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      l10n.scheduleSlotIntervalHint,
                      style: const TextStyle(
                        fontSize: AppSizes.scheduleIntervalHintFontSize,
                        color: AppColors.sub,
                      ),
                    ),
                  ],
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  border: Border.all(color: AppColors.line),
                  borderRadius: const BorderRadius.all(
                    Radius.circular(AppSizes.scheduleIntervalToggleRadius),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(
                    AppSizes.scheduleIntervalTogglePadding,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final minutes
                          in BookingRules.slotIntervalMinutesOptions)
                        _IntervalSegment(
                          key: ScheduleKeys.slotIntervalOption(minutes),
                          name: l10n.scheduleSlotIntervalLabel,
                          label: l10n.slotIntervalOption(minutes),
                          selected: current?.slotIntervalMinutes == minutes,
                          onTap: current != null && !busy
                              ? () => onChanged(
                                  (rules) => rules.copyWith(
                                    slotIntervalMinutes: minutes,
                                  ),
                                )
                              : null,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 予約枠の間隔の切り替えのボタンの 1 つ（高さ 44 以上・幅 58 以上、角丸 9、14px・700）。
/// 選んでいるものは primary の地に onp の文字、ほかは透明の地に ink の文字。
///
/// 読み上げでは、名前 [name]・値 [label]・選択の状態を読む。
class _IntervalSegment extends StatelessWidget {
  const _IntervalSegment({
    required this.name,
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String name;
  final String label;
  final bool selected;

  /// 押したとき。保存の処理中・読み込むまでは `null`（押せない）。
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(
      Radius.circular(AppSizes.scheduleIntervalSegmentRadius),
    );
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      enabled: onTap != null,
      label: name,
      value: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? AppColors.primary : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: AppSizes.scheduleIntervalSegmentMinWidth,
              minHeight: AppSizes.tapTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.scheduleIntervalSegmentHorizontalPadding,
              ),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: AppSizes.segmentFontSize,
                    fontWeight: FontWeight.w700,
                    color: selected ? AppColors.onp : AppColors.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 「予約を受け付ける期間」と「当日予約の締切」の値の文言（#112 要件 3）。
extension on AppLocalizations {
  /// 「2週間先まで」「1か月先まで」「2か月先まで」「3か月先まで」。
  String bookingDaysAheadOption(int days) => switch (days) {
    14 => bookingDaysAhead14,
    30 => bookingDaysAhead30,
    60 => bookingDaysAhead60,
    90 => bookingDaysAhead90,
    _ => throw ArgumentError.value(days, 'days', '選択肢にない日数'),
  };

  /// 「受け付けない」「開始{n}時間前」。
  String sameDayCutoffOption(int? hours) => switch (hours) {
    null => sameDayCutoffNone,
    final hours => sameDayCutoffHoursBefore(hours),
  };
}

/// 予約の決まりの行（アイコン・名前・今の値・右向きの矢印）。
///
/// 保存の処理中は押せない。読み上げでは、名前と今の値を読む。
///
/// デザイン案: `display:flex;align-items:center;gap:14px;min-height:56px;`
/// `padding:0 16px`
class _RuleRow extends StatelessWidget {
  const _RuleRow({
    required this.rowKey,
    required this.valueKey,
    required this.glyph,
    required this.label,
    required this.value,
    required this.enabled,
    required this.onTap,
  });

  final Key rowKey;
  final Key valueKey;
  final AppIconGlyph glyph;
  final String label;
  final String value;

  /// 押せるか（保存の処理中は、どの行も押せない）。
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onTap = enabled ? this.onTap : null;
    return Semantics(
      key: rowKey,
      button: true,
      enabled: enabled,
      label: label,
      value: value,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSizes.scheduleRuleRowMinHeight,
          ),
          child: Padding(
            padding: AppSizes.scheduleRuleRowPadding,
            child: Row(
              spacing: AppSizes.scheduleRuleRowGap,
              children: [
                AppIcon(
                  glyph,
                  size: AppSizes.scheduleRuleIconSize,
                  color: AppColors.pd,
                ),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: AppSizes.listRowFontSize,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                // 値は短い（「前日18時」など）ので折り返さず、名前のほうを折り返す。
                Text(
                  value,
                  key: valueKey,
                  style: const TextStyle(
                    fontSize: AppSizes.scheduleRuleValueFontSize,
                    color: AppColors.sub,
                  ),
                ),
                const AppIcon(
                  AppIconGlyph.chevronRight,
                  size: AppSizes.scheduleRuleChevronSize,
                  color: AppColors.sub,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
