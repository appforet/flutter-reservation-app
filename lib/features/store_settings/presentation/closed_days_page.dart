import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/store_settings/presentation/store_settings_providers.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 休業日の画面の Key（文言の変更で壊れないもの）。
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
/// 休業日は予約できる期間（30 日先まで）より先にも入れられるよう、1 年先まで選べるようにする。
const closedDaysSelectableDays = 365;

/// 休業日（`/staff/settings/closed-days`、要件 50）。
///
/// 「休業日を追加」（押すと日付を選ぶ）と、今日以降の休業日の一覧
/// （「2026年11月25日（水）」の形。行ごとに削除のボタン）を出す。
class ClosedDaysPage extends ConsumerStatefulWidget {
  const ClosedDaysPage({super.key});

  @override
  ConsumerState<ClosedDaysPage> createState() => _ClosedDaysPageState();
}

class _ClosedDaysPageState extends ConsumerState<ClosedDaysPage> {
  /// 日本時間の次の日の 0:00 に、「今日」を求め直させるタイマー。
  Timer? _dayChange;

  /// [_dayChange] を、どの「今日」のために仕掛けたか。
  JstDate? _dayChangeFor;

  /// 開いたまま日付が変わったら、「今日」を求め直す（過ぎた日を一覧に残さない）。
  /// タイマーは画面が持ち、画面を閉じたら止める。
  void _watchDayChange(JstDate today) {
    if (_dayChangeFor == today) return;
    _dayChange?.cancel();
    _dayChangeFor = today;
    final now = ref.read(clockProvider).now();
    final nextDay = today.addDays(1).at(const JstTime(0, 0));
    _dayChange = Timer(
      nextDay.difference(now),
      () => ref.invalidate(closedDaysTodayProvider),
    );
  }

  @override
  void dispose() {
    _dayChange?.cancel();
    super.dispose();
  }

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
    await ref
        .read(closedDaysEditorProvider.notifier)
        .add(JstDate(picked.year, picked.month, picked.day));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final busy = ref.watch(closedDaysEditorProvider).isLoading;
    _watchDayChange(ref.watch(closedDaysTodayProvider));

    ref.listen(closedDaysEditorProvider, (previous, next) {
      if (previous?.isLoading != true || next.isLoading) return;
      switch (next) {
        case AsyncError(:final error):
          unawaited(handleWriteFailure(context, ref, error));
        case AsyncData():
          showWriteSucceeded(context, l10n.saved);
        case AsyncLoading():
          break;
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.closedDaysTitle),
        actions: const [AccountMenuButton()],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                key: ClosedDaysKeys.add,
                onPressed: busy ? null : () => unawaited(_pickAndAdd()),
                icon: busy
                    ? const SizedBox.square(
                        key: ClosedDaysKeys.adding,
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add),
                label: Text(l10n.addClosedDay),
              ),
            ),
          ),
          Expanded(
            child: AsyncSection(
              value: ref.watch(upcomingClosedDatesProvider),
              onRetry: () => ref.invalidate(upcomingClosedDatesProvider),
              data: (dates) => ListView(
                key: ClosedDaysKeys.list,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final date in dates)
                    _ClosedDayRow(
                      date: date,
                      onRemove: busy
                          ? null
                          : () => unawaited(
                              ref
                                  .read(closedDaysEditorProvider.notifier)
                                  .remove(date),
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

class _ClosedDayRow extends StatelessWidget {
  const _ClosedDayRow({required this.date, required this.onRemove});

  final JstDate date;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final label = l10n.yearMonthDayWeekday(
      date.year,
      date.month,
      date.day,
      l10n.weekdayOf(date),
    );
    return Container(
      key: ClosedDaysKeys.row(date),
      constraints: const BoxConstraints(minHeight: 56),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 16))),
          IconButton(
            key: ClosedDaysKeys.remove(date),
            tooltip: l10n.removeClosedDay(label),
            color: colors.onSurfaceVariant,
            onPressed: onRemove,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }
}
