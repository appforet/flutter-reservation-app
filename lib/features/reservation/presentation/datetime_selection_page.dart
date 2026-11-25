import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/day_change_timer.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/url/phone_call.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/single_navigation.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/application/slot_availability_providers.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/booking_week.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/reservation/domain/week_grid.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_format.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_steps.dart';
import 'package:reservation_app/features/reservation/presentation/selected_menu_banner.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 日時選択の Key（文言の変更で壊れないもの）。
abstract final class DatetimeSelectionKeys {
  static const previousWeek = Key('datetime.previousWeek');
  static const nextWeek = Key('datetime.nextWeek');
  static const yearMonth = Key('datetime.yearMonth');
  static const noAvailabilityThisWeek = Key('datetime.noAvailabilityThisWeek');
  static const noBookableDates = Key('datetime.noBookableDates');
  static const phoneLink = Key('datetime.phoneLink');

  /// 本文全体のスクロール（縦が足りないときだけ動く、#60）。
  static const body = Key('datetime.body');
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
    with SingleNavigation, DayChangeTimer {
  /// 表に出している週の最初の日。`null` なら、まだ決めていない。
  ///
  /// 週（[BookingWeek]）そのものではなく日付で持つ。開いたまま日付が変わって
  /// 予約できる期間が求め直されたときに、新しい期間で週を決め直すため。
  JstDate? _weekStart;

  @override
  void didUpdateWidget(DatetimeSelectionPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 内容の確認から戻されたとき（#33 要件 40）は、開いていた画面のまま
    // 新しい日が渡されるので、その日を含む週に替える。
    final date = widget.initialDate;
    if (date != null && date != oldWidget.initialDate) _weekStart = date;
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
    // 開いたまま日付が変わったら、予約できる期間を求め直す（要件 18。当日になった
    // 日を ○ のまま残さない）。
    callOnDayChange(
      today: period.today,
      now: ref.read(clockProvider).now(),
      onDayChange: () => ref.invalidate(bookingPeriodProvider),
    );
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
              child: _Body(
                menu: menu,
                week: week,
                onWeekChanged: (week) =>
                    setState(() => _weekStart = week.dates.first),
                onSelect: _select,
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
    // 空き枠の購読は build の中で取る（LayoutBuilder などの builder の中で取ると、
    // 描き直すたびに購読が切れて、つなぎ直しになる）。
    final availability = ref.watch(
      slotAvailabilityProvider(menu.durationMinutes),
    );
    // 縦が足りるときは、表が残りの高さいっぱいに広がり、表の中だけをスクロールする。
    // 足りないとき（横向きのスマホなど、#60）は、表を見出しと 3 行ぶんの高さに
    // 保ったまま、本文全体（帯・週の切り替え・表・凡例・当日の案内）をスクロールする。
    // SliverFillRemaining は、中身の高さ（表は最低の高さで数える）が表示域より
    // 低ければ表示域の高さに、高ければ中身の高さにする。
    return CustomScrollView(
      key: DatetimeSelectionKeys.body,
      // iOS でステータスバーを押したときに戻るのは、これまでどおり表の中にする。
      primary: false,
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            // 通知は浮いたタブバーの上に出るので、下はタブバーのぶんの余白
            // （外枠が渡す）に、通知の高さの余白（末尾の SnackBarInsetSpacer）を重ねる。
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              12 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                SelectedMenuBanner(menu: menu),
                _WeekNavigator(week: week, onChanged: onWeekChanged),
                Expanded(
                  // 高さは Expanded が決める。最低の高さは、本文全体の高さを
                  // 求めるときに、表を見出しと 3 行ぶんで数えるためのもの
                  // （読み込み中・失敗の表示でも、同じ高さを空けておく）。
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: WeekTable.minHeightOf(context),
                    ),
                    child: Builder(
                      builder: (context) =>
                          NotificationListener<OverscrollNotification>(
                            onNotification: (notification) =>
                                _passOverscrollToBody(context, notification),
                            child: AsyncSection(
                              value: availability,
                              onRetry: () => _retrySlotAvailability(ref),
                              data: (availability) => _Table(
                                week: week,
                                availability: availability,
                                onSelect: onSelect,
                              ),
                            ),
                          ),
                    ),
                  ),
                ),
                const _Legend(),
                // 通知が出ている間も、当日の案内（電話番号）まで通知の上に出せる
                // （#56）。縦が足りるときは、表が通知の高さだけ縮む。余白の前に
                // 列の間隔が入らないよう、当日の案内とまとめる。
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [_SameDayNotice(), SnackBarInsetSpacer()],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 表の中を端までスクロールしたあとのドラッグを、本文全体のスクロールに渡す
  /// （縦が足りないとき、表の上をなぞっても電話番号まで下ろせる、#60）。
  ///
  /// [context] は本文全体のスクロールの内側のもの。縦が足りるときは本文全体が
  /// 動かないので、何もしない。マウスのホイールは、表が動けないときは Flutter が
  /// 本文全体に渡すので、ここではドラッグだけを扱う。
  static bool _passOverscrollToBody(
    BuildContext context,
    OverscrollNotification notification,
  ) {
    if (notification.depth != 0 || notification.dragDetails == null) {
      return false;
    }
    final body = Scrollable.maybeOf(context)?.position;
    if (body == null) return false;
    final target = (body.pixels + notification.overscroll).clamp(
      body.minScrollExtent,
      body.maxScrollExtent,
    );
    if (target != body.pixels) body.jumpTo(target);
    return false;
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
          // 高さは Expanded が決める。SizedBox は、本文全体の高さを求めるときに、
          // 表を（全部の行ではなく）見出しと 3 行ぶんで数えるためのもの。案内が
          // 出ても、そのぶんを足して数えるので、表はこの高さを保つ。
          child: SizedBox(
            height: WeekTable.minHeightOf(context),
            child: WeekTable(grid: grid, onSelect: onSelect),
          ),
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
            onTap: () => unawaited(callPhone(ref, phoneNumber)),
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

/// 空き枠の判定に使うものを、すべて読み直す（「再試行」）。
void _retrySlotAvailability(WidgetRef ref) {
  final period = ref.read(bookingPeriodProvider);
  ref
    ..invalidate(businessHoursProvider)
    ..invalidate(closedDatesProvider(period))
    ..invalidate(assignedStaffMemberProvider)
    ..invalidate(occupiedSlotsProvider(period));
}
