import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/day_change_timer.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/url/phone_call.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_reservation_steps.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/single_navigation.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/application/slot_availability_providers.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/booking_week.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/reservation/domain/week_grid.dart';
import 'package:reservation_app/features/reservation/presentation/booking_action_bar.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_format.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 日時選択の Key（文言の変更で壊れないもの）。
abstract final class DatetimeSelectionKeys {
  static const previousWeek = Key('datetime.previousWeek');
  static const nextWeek = Key('datetime.nextWeek');

  /// 表の上の、表の 7 日の範囲（「2026年 11月23日〜29日」）。
  static const yearMonth = Key('datetime.yearMonth');
  static const noAvailabilityThisWeek = Key('datetime.noAvailabilityThisWeek');
  static const noBookableDates = Key('datetime.noBookableDates');
  static const phoneLink = Key('datetime.phoneLink');

  /// 選んだメニューの欄の「変更」。
  static const changeMenu = Key('datetime.changeMenu');

  /// 下の欄の、選んでいる日時の表示。
  static const selected = Key('datetime.selected');

  /// 「確認画面へ」。
  static const next = Key('datetime.next');

  /// 本文全体のスクロール（縦が足りないときだけ動く、#60）。
  static const body = Key('datetime.body');
}

/// 予約の流れの 2: 日時選択（`/reserve/datetime`、#33 要件 28〜44）。
///
/// 選んだメニューの欄と、週の空き枠の表を出す。◎ を押すと、その日時を選ぶ
/// （下の欄の「選択中の日時」に出る）。「確認画面へ」で内容の確認に進む。
///
/// デザイン案: docs/design/BookDate.dc.html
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
    with DayChangeTimer {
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

  void _select(JstDate date, JstTime time) =>
      ref.read(reservationFlowProvider.notifier).selectStartAt(date.at(time));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final draft = ref.watch(reservationFlowProvider);
    final menu = draft.menu;
    final period = ref.watch(bookingPeriodProvider);
    // 開いたまま日付が変わったら、予約できる期間を求め直す（要件 18。当日になった
    // 日を ◎ のまま残さない）。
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
      appBar: AppTopBar(
        title: l10n.reserveFlowTitle,
        onBack: () => Navigator.maybePop(context),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppReservationSteps(current: ReservationStep.datetime),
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
      // 画面下部の通知は、この欄の上に出る（ボタンに重ならない、#53）。
      bottomNavigationBar: menu == null ? null : _NextBar(menu: menu),
    );
  }
}

/// 選んでいる日時のうち、今も予約できるもの（◎ の枠）。
///
/// 確定の時点で埋まっていて日時選択に戻されたとき（#33 要件 40）や、選んだあとに
/// 枠が埋まったときは、選んでいないことにする（埋まった日時で先に進ませない）。
DateTime? _bookableSelection(WidgetRef ref, Menu menu) {
  final startAt = ref.watch(reservationFlowProvider.select((d) => d.startAt));
  final availability = ref
      .watch(slotAvailabilityProvider(menu.durationMinutes))
      .value;
  if (startAt == null || availability == null) return null;
  final mark = availability.markAt(
    JstDate.fromInstant(startAt),
    JstTime.fromInstant(startAt),
  );
  return mark == SlotMark.available ? startAt : null;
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
    final selected = _bookableSelection(ref, menu);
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
            // 下の欄が下のタブのぶんの余白を受け持つ。通知の高さの余白は、
            // 末尾の SnackBarInsetSpacer が足す。
            padding: AppSizes.bookingBodyPadding.copyWith(
              bottom: AppSizes.bookingDateGap,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSizes.bookingDateGap,
              children: [
                _SelectedMenu(menu: menu),
                _WeekNavigator(week: week, onChanged: onWeekChanged),
                const _Legend(),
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
                                selected: selected,
                                onSelect: onSelect,
                              ),
                            ),
                          ),
                    ),
                  ),
                ),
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

/// 選んだメニューの欄（名前と所要時間、「変更」でメニュー選択に戻る、#33 要件 29）。
class _SelectedMenu extends StatelessWidget {
  const _SelectedMenu({required this.menu});

  final Menu menu;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: AppSizes.selectedMenuPadding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(AppSizes.selectedMenuRadius),
      ),
      child: Row(
        spacing: AppSizes.selectedMenuGap,
        children: [
          const AppIcon(
            AppIconGlyph.list,
            size: AppSizes.smallIconSize,
            color: AppColors.pd,
          ),
          Expanded(
            child: Text(
              l10n.menuNameWithDuration(
                menu.name,
                l10n.menuDuration(menu.durationMinutes),
              ),
              style: const TextStyle(
                fontSize: AppSizes.selectedMenuFontSize,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
          Semantics(
            link: true,
            child: InkWell(
              key: DatetimeSelectionKeys.changeMenu,
              // メニュー選択はこの画面の下にある（ホームのメニューのカードから
              // 来たときも、`go` で「メニュー選択 → 日時選択」と積まれている）。
              onTap: () => Navigator.maybePop(context),
              borderRadius: BorderRadius.circular(AppSizes.weekButtonRadius),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: AppSizes.tapTarget,
                  minHeight: AppSizes.tapTarget,
                ),
                child: Center(
                  child: Text(
                    l10n.changeMenu,
                    style: const TextStyle(
                      fontSize: AppSizes.selectedMenuLinkFontSize,
                      fontWeight: FontWeight.w700,
                      color: AppColors.pd,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 前の週・表の 7 日の範囲・次の週（#33 要件 30・33）。
class _WeekNavigator extends StatelessWidget {
  const _WeekNavigator({required this.week, required this.onChanged});

  final BookingWeek week;
  final ValueChanged<BookingWeek> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        _WeekButton(
          key: DatetimeSelectionKeys.previousWeek,
          icon: AppIconGlyph.chevronLeft,
          tooltip: l10n.previousWeek,
          onPressed: week.hasPrevious ? () => onChanged(week.previous) : null,
        ),
        Expanded(
          // 1 行に収まらないとき（文字を大きくしたときなど）は、縮めて 1 行で出す。
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              l10n.weekRangeOf(week.dates),
              key: DatetimeSelectionKeys.yearMonth,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppFonts.heading,
                fontFamilyFallback: AppFonts.headingFallback,
                fontSize: AppSizes.weekRangeFontSize,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
        ),
        _WeekButton(
          key: DatetimeSelectionKeys.nextWeek,
          icon: AppIconGlyph.chevronRight,
          tooltip: l10n.nextWeek,
          onPressed: week.hasNext ? () => onChanged(week.next) : null,
        ),
      ],
    );
  }
}

/// 前の週・次の週のボタン（44×44、白の地に line の枠線、角丸 12）。
/// 押せないときは、アイコンを補足の色にする（デザイン案の「前の週」）。
class _WeekButton extends StatelessWidget {
  const _WeekButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final AppIconGlyph icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: AppIcon(icon),
      iconSize: AppSizes.smallIconSize,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(AppSizes.tapTarget),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: AppColors.surface,
        disabledBackgroundColor: AppColors.surface,
        foregroundColor: AppColors.ink,
        disabledForegroundColor: AppColors.line,
        side: const BorderSide(color: AppColors.line),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(AppSizes.weekButtonRadius),
          ),
        ),
      ),
    );
  }
}

/// 空きの案内（#33 要件 39）と、週の表。
class _Table extends StatelessWidget {
  const _Table({
    required this.week,
    required this.availability,
    required this.selected,
    required this.onSelect,
  });

  final BookingWeek week;
  final SlotAvailability availability;
  final DateTime? selected;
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
      spacing: AppSizes.bookingActionBarGap,
      children: [
        if (message != null)
          Text(
            message.$2,
            key: message.$1,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.sub,
            ),
          ),
        Expanded(
          // 高さは Expanded が決める。SizedBox は、本文全体の高さを求めるときに、
          // 表を（全部の行ではなく）見出しと 3 行ぶんで数えるためのもの。案内が
          // 出ても、そのぶんを足して数えるので、表はこの高さを保つ。
          child: SizedBox(
            height: WeekTable.minHeightOf(context),
            child: WeekTable(
              grid: grid,
              selected: selected,
              onSelect: onSelect,
            ),
          ),
        ),
      ],
    );
  }
}

/// 凡例「◎ 予約できます」「× 予約済み」「休 定休日」「− 受け付けていません」
/// （#33 要件 37、デザイン案 BookDate）。「−」はデザイン案にないので、同じ形で足す。
class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget item(String mark, TextStyle markStyle, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Text(mark, style: markStyle),
        Text(label),
      ],
    );
    const closedStyle = TextStyle(
      fontSize: AppSizes.legendClosedMarkFontSize,
      fontWeight: FontWeight.w700,
    );
    return Semantics(
      container: true,
      label: l10n.legendLabel,
      child: DefaultTextStyle.merge(
        style: const TextStyle(
          fontSize: AppSizes.legendFontSize,
          color: AppColors.sub,
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSizes.legendGap,
          runSpacing: 4,
          children: [
            item(
              l10n.slotMarkAvailable,
              const TextStyle(
                fontSize: AppSizes.legendAvailableMarkFontSize,
                color: AppColors.primary,
              ),
              l10n.legendAvailable,
            ),
            item(
              l10n.slotMarkUnavailable,
              const TextStyle(fontSize: AppSizes.legendUnavailableMarkFontSize),
              l10n.legendUnavailable,
            ),
            item(l10n.slotMarkClosed, closedStyle, l10n.legendClosed),
            item(
              l10n.slotMarkNotAccepting,
              closedStyle,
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
    final phoneNumber = l10n.storePhoneNumber;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        Text(
          l10n.sameDayReservationNotice,
          style: const TextStyle(
            fontSize: AppSizes.legendFontSize,
            color: AppColors.sub,
          ),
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
                style: const TextStyle(
                  fontSize: AppSizes.legendFontSize,
                  fontWeight: FontWeight.w700,
                  color: AppColors.pd,
                  decoration: TextDecoration.underline,
                  decorationColor: AppColors.pd,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 下の欄: 「選択中の日時」と「確認画面へ」。
class _NextBar extends ConsumerStatefulWidget {
  const _NextBar({required this.menu});

  final Menu menu;

  @override
  ConsumerState<_NextBar> createState() => _NextBarState();
}

class _NextBarState extends ConsumerState<_NextBar> with SingleNavigation {
  void _open() => navigateOnce(() {
    // 積み重ねて開き、内容の確認の「戻る」で日時選択に戻れるようにする。
    unawaited(context.push(AppRoutes.reserveConfirm));
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final selected = _bookableSelection(ref, widget.menu);
    return BookingActionBar(
      label: l10n.selectedDateTimeLabel,
      value: Text(
        selected == null
            ? l10n.notSelected
            : l10n.selectedDateTimeValue(
                l10n.monthDayWeekdayOf(JstDate.fromInstant(selected)),
                formatTime(JstTime.fromInstant(selected)),
              ),
        key: DatetimeSelectionKeys.selected,
        textAlign: TextAlign.end,
        style: selected == null
            ? const TextStyle(
                fontSize: AppSizes.bookingActionBarFontSize,
                color: AppColors.sub,
              )
            : const TextStyle(
                fontSize: AppSizes.bookingActionBarValueFontSize,
                fontWeight: FontWeight.w700,
                color: AppColors.pd,
              ),
      ),
      button: AppPrimaryButton(
        key: DatetimeSelectionKeys.next,
        label: l10n.toConfirmButton,
        onPressed: selected == null ? null : _open,
      ),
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
