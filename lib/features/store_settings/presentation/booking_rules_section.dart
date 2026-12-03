import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_option_sheet.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_list_card.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_page.dart';
import 'package:reservation_app/features/store_settings/presentation/store_settings_providers.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 「予約枠の設定」の、予約の決まりの行のカード（#112 要件 1・3〜7）。
///
/// 上から「予約を受け付ける期間」「当日予約の締切」「キャンセル受付期限」の行を出す
/// （「予約枠の間隔」は、「同時に受け付ける人数」と同じカードの [SlotIntervalRow]）。
/// 行を押すと選択肢のボトムシートを開き、選んだら
/// すぐ保存する（休業日の追加・削除と同じ）。保存中は、どの行も押せず、保存している
/// 行に進行表示を出す。読み込み中・失敗は、このカードの場所に出す。
///
/// デザイン案: docs/2-basic-design/design/AdminSchedule.dc.html の「予約枠の設定」の 2 つ目のカード
class BookingRulesSection extends ConsumerStatefulWidget {
  const BookingRulesSection({super.key});

  @override
  ConsumerState<BookingRulesSection> createState() =>
      _BookingRulesSectionState();
}

/// 予約の決まりの行。
enum _RuleRowId { bookingDaysAhead, sameDayCutoff, cancelDeadline }

/// 予約の決まりの設定を保存し、結果を知らせる（[BookingRulesSection] と
/// [SlotIntervalRow] で同じにする。#112 要件 4）。
mixin _BookingRulesWriter<W extends ConsumerStatefulWidget>
    on ConsumerState<W> {
  /// [rules] を保存し、結果を知らせる。
  ///
  /// 書き込みの間に画面を離れても失敗を知らせられるよう（認証の失効ならダイアログを
  /// 出してログアウトする。#87 要件 36）、失敗の表示に要るものは先に取り出しておく
  /// （休業日の追加・削除と同じ）。
  Future<void> saveRules(BookingRules rules) async {
    final l10n = AppLocalizations.of(context);
    final onFailure = WriteFailureHandler.of(
      context,
      ref,
      signOut: ref.read(authServiceProvider).signOutAfterSessionExpired,
    );
    final result = await ref
        .read(bookingRulesEditorProvider.notifier)
        .save(rules);
    switch (result) {
      case AsyncError(:final error):
        await onFailure(error);
      case AsyncData(value: true) when mounted:
        showWriteSucceeded(context, l10n.saved);
      case _:
        break;
    }
  }
}

class _BookingRulesSectionState extends ConsumerState<BookingRulesSection>
    with _BookingRulesWriter {
  /// シートを開いている間か。開いている間の二度押しで、シートを重ねて開かない。
  bool _choosing = false;

  /// 保存している行（進行表示を出す行）。保存していなければ `null`。
  _RuleRowId? _savingRow;

  /// [row] の選択肢のシートを開き、選んだら保存する。
  ///
  /// シートは [current]（開いた時点の値）の [valueOf] で開く。保存は、保存の直前の
  /// 値に、選んだ項目だけを [apply] で差し替えて書く（シートを開いている間に、ほかの
  /// 端末でほかの設定が変わっていても元に戻さない）。今と同じ値なら書かない。
  Future<void> _choose<T>(
    BookingRules current, {
    required _RuleRowId row,
    required String title,
    required List<AppOptionSheetItem<T>> options,
    required T Function(BookingRules rules) valueOf,
    required BookingRules Function(BookingRules rules, T value) apply,
  }) async {
    if (_choosing || ref.read(bookingRulesEditorProvider).isLoading) return;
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
    final latest = ref.read(bookingRulesProvider).value ?? current;
    if (chosen.value == valueOf(latest)) return;
    setState(() => _savingRow = row);
    try {
      await saveRules(apply(latest, chosen.value));
    } finally {
      if (mounted) setState(() => _savingRow = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final busy = ref.watch(bookingRulesEditorProvider).isLoading;
    // 進行表示は、押した行に出す（保存の状態だけでは、どの行か分からないため）。
    // 画面を開き直したあとなどで行が分からないときは、出さずに押せないだけにする。
    _RuleRowId? savingRow() => busy ? _savingRow : null;
    return KeyedSubtree(
      key: ScheduleKeys.bookingRules,
      child: AsyncSection(
        value: ref.watch(bookingRulesProvider),
        onRetry: () => ref.invalidate(bookingRulesProvider),
        data: (rules) => ScheduleListCard(
          children: [
            _RuleRow(
              rowKey: ScheduleKeys.bookingDaysAhead,
              valueKey: ScheduleKeys.bookingDaysAheadValue,
              glyph: AppIconGlyph.calendar,
              label: l10n.scheduleBookingDaysAheadLabel,
              value: l10n.bookingDaysAheadOption(rules.bookingDaysAhead),
              enabled: !busy,
              saving: savingRow() == _RuleRowId.bookingDaysAhead,
              onTap: () => unawaited(
                _choose<int>(
                  rules,
                  row: _RuleRowId.bookingDaysAhead,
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
              saving: savingRow() == _RuleRowId.sameDayCutoff,
              onTap: () => unawaited(
                _choose<int?>(
                  rules,
                  row: _RuleRowId.sameDayCutoff,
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
              saving: savingRow() == _RuleRowId.cancelDeadline,
              onTap: () => unawaited(
                _choose<int>(
                  rules,
                  row: _RuleRowId.cancelDeadline,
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
/// 押すとすぐ保存する。保存中（予約の決まりのどれかを保存している間）は押せず、
/// 押したボタンに進行表示を出す（ほかの行と同じ）。読み込むまで（読み込み中・失敗）は、
/// どれも選ばれていない、押せない切り替えを出す。読み込み中・失敗と「再試行」は、
/// 同じ設定を読む [BookingRulesSection] の 1 か所だけに出す（#112 要件 6。失敗と
/// 再試行を「予約枠の設定」の中に 2 つ出さない）。読み上げでは、ボタンごとに
/// 「予約枠の間隔、30分、選択中」のように、名前・値・選択の状態を読む。
///
/// デザイン案: docs/2-basic-design/design/AdminSchedule.dc.html の「予約枠の設定」の 1 つ目のカードの
/// 1 行目（`min-height:60px;padding:8px 16px`。デザイン案の「15分」は出さない）
class SlotIntervalRow extends ConsumerStatefulWidget {
  const SlotIntervalRow({super.key});

  @override
  ConsumerState<SlotIntervalRow> createState() => _SlotIntervalRowState();
}

class _SlotIntervalRowState extends ConsumerState<SlotIntervalRow>
    with _BookingRulesWriter {
  /// 保存している間隔（進行表示を出すボタン）。保存していなければ `null`。
  int? _savingMinutes;

  /// 間隔を [minutes] にして保存する。保存の直前の値に、間隔だけを差し替えて書く
  /// （ほかの端末でほかの設定が変わっていても元に戻さない）。今と同じなら書かない。
  Future<void> _select(BookingRules current, int minutes) async {
    if (ref.read(bookingRulesEditorProvider).isLoading) return;
    final latest = ref.read(bookingRulesProvider).value ?? current;
    if (latest.slotIntervalMinutes == minutes) return;
    setState(() => _savingMinutes = minutes);
    try {
      await saveRules(latest.copyWith(slotIntervalMinutes: minutes));
    } finally {
      if (mounted) setState(() => _savingMinutes = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final busy = ref.watch(bookingRulesEditorProvider).isLoading;
    final value = ref.watch(bookingRulesProvider);
    // 読み込むまでは、選ばれていない、押せない切り替えにする。
    final rules = AsyncSection.showsData(value) ? value.requireValue : null;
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
                          selected: rules?.slotIntervalMinutes == minutes,
                          saving: busy && _savingMinutes == minutes,
                          onTap: switch (rules) {
                            final rules? when !busy => () => unawaited(
                              _select(rules, minutes),
                            ),
                            _ => null,
                          },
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
/// 保存している間は、文字の場所に進行表示を出す（幅は文字のまま変えない）。
/// 読み上げでは、名前 [name]・値 [label]・選択の状態を読む。
class _IntervalSegment extends StatelessWidget {
  const _IntervalSegment({
    required this.name,
    required this.label,
    required this.selected,
    required this.saving,
    required this.onTap,
    super.key,
  });

  final String name;
  final String label;
  final bool selected;

  /// このボタンの間隔を保存しているか（進行表示を出す）。
  final bool saving;

  /// 押したとき。保存中・読み込むまでは `null`（押せない）。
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
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Opacity(
                      opacity: saving ? 0 : 1,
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
                    if (saving)
                      const SizedBox.square(
                        key: ScheduleKeys.bookingRulesSaving,
                        dimension: AppSizes.scheduleRuleProgressSize,
                        child: CircularProgressIndicator(
                          strokeWidth: AppSizes.scheduleRuleProgressStrokeWidth,
                        ),
                      ),
                  ],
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
/// 保存中は押せない。保存しているのがこの行なら、矢印の場所に進行表示を出す。
/// 読み上げでは、名前と今の値を読む。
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
    required this.saving,
    required this.onTap,
  });

  final Key rowKey;
  final Key valueKey;
  final AppIconGlyph glyph;
  final String label;
  final String value;

  /// 押せるか（どれかの行を保存している間は、どの行も押せない）。
  final bool enabled;

  /// この行を保存しているか（矢印の場所に進行表示を出す）。
  final bool saving;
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
                if (saving)
                  const SizedBox.square(
                    key: ScheduleKeys.bookingRulesSaving,
                    dimension: AppSizes.scheduleRuleProgressSize,
                    child: CircularProgressIndicator(
                      strokeWidth: AppSizes.scheduleRuleProgressStrokeWidth,
                    ),
                  )
                else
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
