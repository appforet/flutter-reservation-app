import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/day_change_timer.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_list_card.dart';
import 'package:reservation_app/features/store_settings/presentation/settings_impact_dialog.dart';
import 'package:reservation_app/features/store_settings/presentation/store_settings_providers.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 臨時休業（休業日）の欄の Key（文言の変更で壊れないもの）。
abstract final class ClosedDaysKeys {
  static const add = Key('closedDays.add');
  static const adding = Key('closedDays.adding');
  static const list = Key('closedDays.list');

  /// [date] の行。
  static Key row(JstDate date) =>
      ValueKey('closedDays.row:${date.toIsoString()}');

  /// [date] の行の削除のボタン。
  static Key remove(JstDate date) =>
      ValueKey('closedDays.remove:${date.toIsoString()}');
}

/// 日付の選択で選べる、今日から先の日数。
///
/// 休業日は予約を受け付ける期間（長くても 90 日先まで）より先にも入れられるよう、
/// 1 年先まで選べるようにする。
const closedDaysSelectableDays = 365;

/// 臨時休業（休業日）の欄（要件 50）。
///
/// 今日以降の休業日の一覧（「11/25（水）」の形。行ごとに削除のボタン）と、
/// 「休業日を追加」（押すと日付を選ぶ）を出す。追加・削除は、押したときにすぐ保存する。
///
/// デザイン案: docs/2-basic-design/design/AdminSchedule.dc.html の「臨時休業・受付停止」
class ClosedDaysSection extends ConsumerStatefulWidget {
  const ClosedDaysSection({super.key});

  @override
  ConsumerState<ClosedDaysSection> createState() => _ClosedDaysSectionState();
}

class _ClosedDaysSectionState extends ConsumerState<ClosedDaysSection>
    with DayChangeTimer {
  Future<void> _pickAndAdd() async {
    // 押した時点の時計から今日を求める（開いたまま 0 時をまたいでも、前日を選ばせない）。
    final today = JstDate.fromInstant(ref.read(clockProvider).now());
    // 日付の選択は端末のタイムゾーンの DateTime で扱うので、日本時間の日付の
    // 年月日をそのまま写す（時刻は使わない）。
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(today.year, today.month, today.day),
      // 過去の日付は選べない（要件 50）。
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: DateTime(
        today.year,
        today.month,
        today.day + closedDaysSelectableDays,
      ),
    );
    if (picked == null || !mounted) return;
    // 予約済みの予約にかかるときは、追加の前に確認を出す（要件 53）。
    await _write(
      (editor) => editor.add(
        JstDate(picked.year, picked.month, picked.day),
        confirm: (count) async =>
            mounted && await showSettingsImpactDialog(context, count: count),
      ),
    );
  }

  /// 休業日の追加・削除 [write] を行い、結果を知らせる。
  ///
  /// 書き込みの間に画面を離れても失敗を知らせられるよう（認証の失効ならダイアログを
  /// 出してログアウトする。#87 要件 36）、失敗の表示に要るものは先に取り出しておく。
  Future<void> _write(
    Future<AsyncValue<bool>?> Function(ClosedDaysEditor editor) write,
  ) async {
    final l10n = AppLocalizations.of(context);
    final onFailure = WriteFailureHandler.of(
      context,
      ref,
      signOut: ref.read(authServiceProvider).signOutAfterSessionExpired,
    );
    final result = await write(ref.read(closedDaysEditorProvider.notifier));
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
    final busy = ref.watch(closedDaysEditorProvider).isLoading;
    // 一覧に出すのは、今日以降の休業日。開いたまま日付が変わったら、「今日」を
    // 求め直す（過ぎた日を一覧に残さない）。今日ごとに別の購読になるので、0 時を
    // またいだときは、新しい今日からの一覧が届くまで、いったん読み込み中の表示に
    // なる（前日を含む古い一覧は出し続けない）。
    final today = ref.watch(closedDaysTodayProvider);
    callOnDayChange(
      today: today,
      now: ref.read(clockProvider).now(),
      onDayChange: () => ref.invalidate(closedDaysTodayProvider),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.groupGap,
      children: [
        AsyncSection(
          value: ref.watch(upcomingClosedDatesProvider(today)),
          onRetry: () => ref.invalidate(upcomingClosedDatesProvider(today)),
          // 休業日がないときは、一覧のカードを出さない。
          data: (dates) => dates.isEmpty
              ? const SizedBox.shrink(key: ClosedDaysKeys.list)
              : ScheduleListCard(
                  key: ClosedDaysKeys.list,
                  dividers: false,
                  children: [
                    for (final date in dates)
                      _ClosedDayRow(
                        date: date,
                        today: today,
                        onRemove: busy
                            ? null
                            : () => unawaited(
                                _write((editor) => editor.remove(date)),
                              ),
                      ),
                  ],
                ),
        ),
        AppOutlinedButton(
          key: ClosedDaysKeys.add,
          label: l10n.addClosedDay,
          glyph: AppIconGlyph.plus,
          busy: busy,
          busyKey: ClosedDaysKeys.adding,
          onPressed: () => unawaited(_pickAndAdd()),
        ),
      ],
    );
  }
}

class _ClosedDayRow extends StatelessWidget {
  const _ClosedDayRow({
    required this.date,
    required this.today,
    required this.onRemove,
  });

  final JstDate date;

  /// 今日。今年でない日は、来年の同じ月日と見分けられるように年を付ける。
  final JstDate today;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final weekday = l10n.weekdayOf(date);
    final label = date.year == today.year
        ? l10n.monthDaySlashWeekday(date.month, date.day, weekday)
        : l10n.yearMonthDaySlashWeekday(
            date.year,
            date.month,
            date.day,
            weekday,
          );
    return Padding(
      key: ClosedDaysKeys.row(date),
      padding: AppSizes.closedDayRowPadding,
      child: Row(
        spacing: AppSizes.closedDayRowGap,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: AppSizes.listRowFontSize,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
          IconButton(
            key: ClosedDaysKeys.remove(date),
            tooltip: l10n.removeClosedDay(label),
            color: AppColors.sub,
            iconSize: AppSizes.closedDayRemoveIconSize,
            style: IconButton.styleFrom(
              minimumSize: const Size.square(AppSizes.tapTarget),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onRemove,
            icon: const AppIcon(AppIconGlyph.trash),
          ),
        ],
      ),
    );
  }
}
