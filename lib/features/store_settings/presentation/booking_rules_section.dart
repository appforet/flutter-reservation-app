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
/// 今は「キャンセル受付期限」の行だけを出す（「予約を受け付ける期間」「当日予約の締切」
/// は #125・#126 で足す）。行を押すと選択肢のボトムシートを開き、選んだらすぐ保存する
/// （休業日の追加・削除と同じ）。読み込み中・失敗は、このカードの場所に出す。
///
/// デザイン案: docs/design/AdminSchedule.dc.html の「予約枠の設定」の 2 つ目のカード
class BookingRulesSection extends ConsumerStatefulWidget {
  const BookingRulesSection({super.key});

  @override
  ConsumerState<BookingRulesSection> createState() =>
      _BookingRulesSectionState();
}

class _BookingRulesSectionState extends ConsumerState<BookingRulesSection> {
  /// シートを開いている間か。開いている間の二度押しで、シートを重ねて開かない。
  bool _choosing = false;

  /// キャンセル受付期限を選ぶシートを開き、選んだら保存する。シートは [current]
  /// （開いた時点の値）で開き、保存は保存の直前の値をもとにする。
  Future<void> _chooseCancelDeadline(BookingRules current) async {
    if (_choosing || ref.read(bookingRulesEditorProvider).isLoading) return;
    final l10n = AppLocalizations.of(context);
    _choosing = true;
    final ({int value})? chosen;
    try {
      chosen = await showAppOptionSheet<int>(
        context,
        title: l10n.scheduleCancelDeadlineLabel,
        selected: current.customerCancelDeadlineHour,
        options: [
          for (final hour in BookingRules.customerCancelDeadlineHourOptions)
            (
              value: hour,
              label: l10n.cancelDeadlineOption(hour),
              key: ScheduleKeys.cancelDeadlineOption(hour),
            ),
        ],
      );
    } finally {
      _choosing = false;
    }
    if (chosen == null || !mounted) return;
    // シートを開いている間に、ほかの端末でほかの設定が変わっていることがあるので、
    // 保存の直前の値に、選んだ項目だけを差し替えて書く（元に戻さない）。
    final latest = ref.read(bookingRulesProvider).value ?? current;
    if (chosen.value == latest.customerCancelDeadlineHour) return;
    await _save(latest.copyWith(customerCancelDeadlineHour: chosen.value));
  }

  /// [rules] を保存し、結果を知らせる。
  ///
  /// 書き込みの間に画面を離れても失敗を知らせられるよう（認証の失効ならダイアログを
  /// 出してログアウトする。#87 要件 36）、失敗の表示に要るものは先に取り出しておく
  /// （休業日の追加・削除と同じ）。
  Future<void> _save(BookingRules rules) async {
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final saving = ref.watch(bookingRulesEditorProvider).isLoading;
    return KeyedSubtree(
      key: ScheduleKeys.bookingRules,
      child: AsyncSection(
        value: ref.watch(bookingRulesProvider),
        onRetry: () => ref.invalidate(bookingRulesProvider),
        data: (rules) => ScheduleListCard(
          children: [
            _RuleRow(
              rowKey: ScheduleKeys.cancelDeadline,
              valueKey: ScheduleKeys.cancelDeadlineValue,
              glyph: AppIconGlyph.close,
              label: l10n.scheduleCancelDeadlineLabel,
              value: l10n.cancelDeadlineOption(
                rules.customerCancelDeadlineHour,
              ),
              saving: saving,
              onTap: () => unawaited(_chooseCancelDeadline(rules)),
            ),
          ],
        ),
      ),
    );
  }
}

/// 予約の決まりの行（アイコン・名前・今の値・右向きの矢印）。
///
/// 保存中は押せず、矢印の場所に進行表示を出す。読み上げでは、名前と今の値を読む。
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
    required this.saving,
    required this.onTap,
  });

  final Key rowKey;
  final Key valueKey;
  final AppIconGlyph glyph;
  final String label;
  final String value;
  final bool saving;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onTap = saving ? null : this.onTap;
    return Semantics(
      key: rowKey,
      button: true,
      enabled: !saving,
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
