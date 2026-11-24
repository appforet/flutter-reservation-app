import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/day_change_timer.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/presentation/settings_impact_dialog.dart';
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

class _ClosedDaysPageState extends ConsumerState<ClosedDaysPage>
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
    await ref
        .read(closedDaysEditorProvider.notifier)
        .add(
          JstDate(picked.year, picked.month, picked.day),
          confirm: (count) async =>
              mounted && await showSettingsImpactDialog(context, count: count),
        );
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

    ref.listen(closedDaysEditorProvider, (previous, next) {
      if (previous?.isLoading != true || next.isLoading) return;
      switch (next) {
        case AsyncError(:final error):
          unawaited(
            handleWriteFailure(
              context,
              ref,
              error,
              signOut: ref.read(authServiceProvider).signOutAfterSessionExpired,
            ),
          );
        case AsyncData(value: true):
          showWriteSucceeded(context, l10n.saved);
        case AsyncData() || AsyncLoading():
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
              value: ref.watch(upcomingClosedDatesProvider(today)),
              onRetry: () => ref.invalidate(upcomingClosedDatesProvider(today)),
              data: (dates) => ListView(
                key: ClosedDaysKeys.list,
                // 下は、浮いたタブバーのぶんの余白（外枠が渡す）を空ける。
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  MediaQuery.paddingOf(context).bottom,
                ),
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
                  // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
                  const SnackBarInsetSpacer(),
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
