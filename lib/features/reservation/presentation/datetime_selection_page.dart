import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/url/url_opener.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/single_navigation.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/booking_week.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/reservation/domain/week_grid.dart';
import 'package:reservation_app/features/reservation/presentation/availability_providers.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_format.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_steps.dart';
import 'package:reservation_app/features/reservation/presentation/selected_menu_banner.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 日時選択の Key（文言の変更で壊れないもの）。
abstract final class DatetimeSelectionKeys {
  static const previousWeek = Key('datetime.previousWeek');
  static const nextWeek = Key('datetime.nextWeek');
  static const yearMonth = Key('datetime.yearMonth');
  static const noAvailabilityThisWeek = Key('datetime.noAvailabilityThisWeek');
  static const noBookableDates = Key('datetime.noBookableDates');
  static const phoneLink = Key('datetime.phoneLink');
}

/// 予約の流れの 2: 日時選択（`/reserve/datetime`、#33 要件 28〜44）。
///
/// 選んだメニューの帯と、週の空き枠の表を出す。○ を押すと、その日時を選んで
/// 内容の確認に進む。
class DatetimeSelectionPage extends ConsumerStatefulWidget {
  const DatetimeSelectionPage({this.initialDate, super.key});

  /// 最初に開く週に含める日。`null` なら、選んでいた日時の週、それもなければ
  /// 最初の週（翌日から 7 日）を開く。確定の時点で埋まっていたとき（#33 要件 40）に、
  /// その日を含む週を開くために使う。
  final JstDate? initialDate;

  @override
  ConsumerState<DatetimeSelectionPage> createState() =>
      _DatetimeSelectionPageState();
}

class _DatetimeSelectionPageState extends ConsumerState<DatetimeSelectionPage>
    with SingleNavigation {
  /// 表に出している週の最初の日。`null` なら、まだ決めていない。
  ///
  /// 週（[BookingWeek]）そのものではなく日付で持つ。開いたまま日付が変わって
  /// 予約できる期間が求め直されたときに、新しい期間で週を決め直すため。
  JstDate? _weekStart;

  /// 日本時間の次の日の 0:00 に、予約できる期間を求め直させるタイマー。
  Timer? _dayChange;

  /// [_dayChange] を、どの期間のために仕掛けたか。
  BookingPeriod? _dayChangeFor;

  /// 開いたまま日付が変わったら、予約できる期間を求め直す（要件 18。当日になった
  /// 日を ○ のまま残さない）。タイマーは画面が持ち、画面を閉じたら止める。
  void _watchDayChange(BookingPeriod period) {
    if (_dayChangeFor == period) return;
    _dayChange?.cancel();
    _dayChangeFor = period;
    final now = ref.read(clockProvider).now();
    final nextDay = period.today.addDays(1).at(const JstTime(0, 0));
    _dayChange = Timer(
      nextDay.difference(now),
      () => ref.invalidate(bookingPeriodProvider),
    );
  }

  @override
  void didUpdateWidget(DatetimeSelectionPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 内容の確認から戻されたとき（#33 要件 40）は、開いていた画面のまま
    // 新しい日が渡されるので、その日を含む週に替える。
    final date = widget.initialDate;
    if (date != null && date != oldWidget.initialDate) _weekStart = date;
  }

  @override
  void dispose() {
    _dayChange?.cancel();
    super.dispose();
  }

  void _select(JstDate date, JstTime time) => navigateOnce(() {
    ref.read(reservationFlowProvider.notifier).selectStartAt(date.at(time));
    unawaited(context.push(AppRoutes.reserveConfirm));
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final draft = ref.watch(reservationFlowProvider);
    final menu = draft.menu;
    final period = ref.watch(bookingPeriodProvider);
    _watchDayChange(period);
    final week = BookingWeek.containing(
      period,
      _weekStart ??=
          widget.initialDate ??
          switch (draft.startAt) {
            final startAt? => JstDate.fromInstant(startAt),
            null => period.first,
          },
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.reserveTitle),
        actions: const [AccountMenuButton()],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ReservationSteps(current: ReservationStep.datetime),
          // メニューを選ばずに開いたときは、経路の redirect でメニュー選択に戻す。
          if (menu != null)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: _Body(
                  menu: menu,
                  week: week,
                  onWeekChanged: (week) =>
                      setState(() => _weekStart = week.dates.first),
                  onSelect: _select,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({
    required this.menu,
    required this.week,
    required this.onWeekChanged,
    required this.onSelect,
  });

  final Menu menu;
  final BookingWeek week;
  final ValueChanged<BookingWeek> onWeekChanged;
  final void Function(JstDate date, JstTime time) onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        SelectedMenuBanner(menu: menu),
        _WeekNavigator(week: week, onChanged: onWeekChanged),
        Expanded(
          child: AsyncSection(
            value: ref.watch(slotAvailabilityProvider(menu.durationMinutes)),
            onRetry: () => retrySlotAvailability(ref),
            data: (availability) => _Table(
              week: week,
              availability: availability,
              onSelect: onSelect,
            ),
          ),
        ),
        const _Legend(),
        const _SameDayNotice(),
      ],
    );
  }
}

/// 「前の週へ」・年月・「次の週へ」（#33 要件 30・33）。
class _WeekNavigator extends StatelessWidget {
  const _WeekNavigator({required this.week, required this.onChanged});

  final BookingWeek week;
  final ValueChanged<BookingWeek> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final style = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
    );
    return Row(
      spacing: 4,
      children: [
        OutlinedButton.icon(
          key: DatetimeSelectionKeys.previousWeek,
          style: style,
          onPressed: week.hasPrevious ? () => onChanged(week.previous) : null,
          icon: const Icon(Icons.chevron_left, size: 18),
          label: Text(l10n.previousWeek),
        ),
        Expanded(
          child: Text(
            l10n.yearMonthOf(week.yearMonth),
            key: DatetimeSelectionKeys.yearMonth,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        OutlinedButton.icon(
          key: DatetimeSelectionKeys.nextWeek,
          style: style,
          iconAlignment: IconAlignment.end,
          onPressed: week.hasNext ? () => onChanged(week.next) : null,
          icon: const Icon(Icons.chevron_right, size: 18),
          label: Text(l10n.nextWeek),
        ),
      ],
    );
  }
}

/// 空きの案内（#33 要件 39）と、週の表。
class _Table extends StatelessWidget {
  const _Table({
    required this.week,
    required this.availability,
    required this.onSelect,
  });

  final BookingWeek week;
  final SlotAvailability availability;
  final void Function(JstDate date, JstTime time) onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final grid = WeekGrid.build(week: week, availability: availability);
    final message = !availability.hasAnyAvailable
        ? (DatetimeSelectionKeys.noBookableDates, l10n.noBookableDates)
        : !grid.hasAvailable
        ? (
            DatetimeSelectionKeys.noAvailabilityThisWeek,
            l10n.noAvailabilityThisWeek,
          )
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (message != null)
          Text(
            message.$2,
            key: message.$1,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        Expanded(
          child: WeekTable(grid: grid, onSelect: onSelect),
        ),
      ],
    );
  }
}

/// 凡例「○ 予約できます」「× 予約できません」「- 受け付けていません」（#33 要件 37）。
class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    Widget item(Widget mark, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [mark, Text(label)],
    );
    return Semantics(
      container: true,
      label: l10n.legendLabel,
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontSize: 12),
        child: Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            item(
              Text(
                l10n.slotMarkAvailable,
                style: TextStyle(color: primary, fontWeight: FontWeight.w700),
              ),
              l10n.legendAvailable,
            ),
            item(
              Text(
                l10n.slotMarkUnavailable,
                style: const TextStyle(color: AppTheme.slotUnavailableText),
              ),
              l10n.legendUnavailable,
            ),
            item(
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppTheme.slotNotAcceptingBackground,
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Text(
                    l10n.slotMarkNotAccepting,
                    style: const TextStyle(
                      color: AppTheme.slotNotAcceptingText,
                    ),
                  ),
                ),
              ),
              l10n.legendNotAccepting,
            ),
          ],
        ),
      ),
    );
  }
}

/// 電話をかける。開けるアプリがない（タブレット・シミュレータなど）ときや
/// 失敗したときは、記録だけをして画面はそのままにする（案内の文言は仕様にない）。
Future<void> _call(WidgetRef ref, String phoneNumber) async {
  final logger = ref.read(appLoggerProvider);
  final uri = telUri(phoneNumber);
  try {
    if (!await ref.read(urlOpenerProvider).open(uri)) {
      logger.error('電話をかけるアプリを開けませんでした: $uri');
    }
  } on Object catch (error, stackTrace) {
    logger.error(
      '電話をかけるアプリを開けませんでした: $uri',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

/// 案内「当日のご予約は、お電話でお問い合わせください」と、電話番号のリンク（#33 要件 37）。
class _SameDayNotice extends ConsumerWidget {
  const _SameDayNotice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final phoneNumber = l10n.storePhoneNumber;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        Text(
          l10n.sameDayReservationNotice,
          style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
        ),
        Semantics(
          link: true,
          child: InkWell(
            key: DatetimeSelectionKeys.phoneLink,
            onTap: () => unawaited(_call(ref, phoneNumber)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                phoneNumber,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: colors.primary,
                  decoration: TextDecoration.underline,
                  decorationColor: colors.primary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
