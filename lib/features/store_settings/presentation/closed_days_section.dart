import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncValue;
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_list_card.dart';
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
/// 値と追加・削除の操作は、画面（`SchedulePage`）から受け取る（#202 要件 9）。
/// 予約済みの予約にかかるときの確認（要件 53）と、結果の知らせは、画面が出す。
///
/// デザイン案: docs/2-basic-design/design/AdminSchedule.dc.html の「臨時休業・受付停止」
class ClosedDaysSection extends StatelessWidget {
  const ClosedDaysSection({
    required this.today,
    required this.dates,
    required this.busy,
    required this.adding,
    required this.onRetry,
    required this.firstSelectableDay,
    required this.onAdd,
    required this.onRemove,
    super.key,
  });

  /// 今日（日本時間）。今年でない日は、年を付けて出す。
  final JstDate today;

  /// [today] 以降の休業日（日付の順）。開いたまま日付が変わったら、画面が新しい今日
  /// からの一覧を渡す（過ぎた日を一覧に残さない）。
  final AsyncValue<List<JstDate>> dates;

  /// 保存の処理中か（「保存する」と休業日の追加・削除。追加・削除のボタンを押せなく
  /// する。#281 要件 15）。
  final bool busy;

  /// 休業日の追加・削除の処理中か（追加のボタンに進行表示を出す）。「保存する」の
  /// 処理中は、進行表示を「保存する」にだけ出すので、`false` にする。
  final bool adding;

  /// 読み込みの「再試行」。
  final VoidCallback onRetry;

  /// 日付の選択で選べる最初の日（押した時点の今日）。
  final JstDate Function() firstSelectableDay;

  /// 休業日に追加し、結果を知らせる（引数は追加する日）。
  final Future<void> Function(JstDate date) onAdd;

  /// 休業日から外し、結果を知らせる（引数は外す日）。
  final Future<void> Function(JstDate date) onRemove;

  Future<void> _pickAndAdd(BuildContext context) async {
    // 押した時点の時計から今日を求める（開いたまま 0 時をまたいでも、前日を選ばせない）。
    final today = firstSelectableDay();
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
    if (picked == null || !context.mounted) return;
    // 予約済みの予約にかかるときは、追加の前に確認を出す（要件 53。画面が出す）。
    await onAdd(JstDate(picked.year, picked.month, picked.day));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.groupGap,
      children: [
        AsyncSection(
          value: dates,
          onRetry: onRetry,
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
                        onRemove: busy ? null : () => unawaited(onRemove(date)),
                      ),
                  ],
                ),
        ),
        AppOutlinedButton(
          key: ClosedDaysKeys.add,
          label: l10n.addClosedDay,
          glyph: AppIconGlyph.plus,
          busy: adding,
          busyKey: ClosedDaysKeys.adding,
          onPressed: busy ? null : () => unawaited(_pickAndAdd(context)),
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
