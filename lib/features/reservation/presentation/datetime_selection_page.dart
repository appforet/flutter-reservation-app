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
import 'package:reservation_app/core/widgets/app_dialog.dart';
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

  /// 当日の予約の案内（#112 要件 19）。
  static const sameDayNotice = Key('datetime.sameDayNotice');

  /// 凡例の電話の印（表に電話の印があるときだけ）。
  static const legendCallToBook = Key('datetime.legendCallToBook');

  /// 当日の電話のダイアログの「電話する」。
  static const callDialogCall = Key('datetime.callDialogCall');

  /// 当日の電話のダイアログの「閉じる」。
  static const callDialogClose = Key('datetime.callDialogClose');

  /// 選んだメニューの欄の「変更」。
  static const changeMenu = Key('datetime.changeMenu');

  /// 下の欄の、選んでいる日時の表示。
  static const selected = Key('datetime.selected');

  /// 「確認画面へ」。
  static const next = Key('datetime.next');

  /// 本文全体のスクロール（表もこの中で一緒に動く）。
  static const body = Key('datetime.body');
}

/// 予約の流れの 2: 日時選択（`/reserve/datetime`、#33 要件 28〜44）。
///
/// 選んだメニューの欄と、週の空き枠の表を出す。◎ を押すと、その日時を選ぶ
/// （下の欄の「選択中の日時」に出る）。「確認画面へ」で内容の確認に進む。
///
/// デザイン案: docs/2-basic-design/design/BookDate.dc.html
class DatetimeSelectionPage extends ConsumerStatefulWidget {
  const DatetimeSelectionPage({this.initialDate, super.key});

  /// 最初に開く週に含める日。`null` なら、選んでいた日時の週、それもなければ
  /// 最初の週（予約できる期間の最初の日から 7 日）を開く。確定の時点で埋まっていたとき（#33 要件 40）に、
  /// その日を含む週を開くために使う。
  final JstDate? initialDate;

  @override
  ConsumerState<DatetimeSelectionPage> createState() =>
      _DatetimeSelectionPageState();
}

class _DatetimeSelectionPageState extends ConsumerState<DatetimeSelectionPage>
    with DayChangeTimer {
  /// 表に出している週の番号（最初の週が 0）。`null` なら、まだ決めていない。
  ///
  /// 週（[BookingWeek]）そのものではなく番号で持ち、予約できる期間が求め直される
  /// たびに、新しい期間のその番号の週を出す。日付で持つと、開いたまま日付が変わった
  /// ときや、スタッフが当日予約の設定を変えて期間の最初の日がずれたときに、週の
  /// 区切りがずれて 1 つ前の週に戻ってしまう（PR #130 のレビュー）。
  int? _weekIndex;

  /// 次に出す週に含める日。最初に開くときと、内容の確認から戻されたとき（#33 要件 40）
  /// に、その日を含む週を決めるために使い、決めたら [_weekIndex] にして消す。
  JstDate? _weekTarget;

  /// 今日の予約枠の印が「−」に変わる次の時刻に、予約できる期間を求め直させる
  /// タイマー（当日予約を受け付けるときは締切、受け付けないときは電話の印の開始
  /// 時刻。PR #130 のレビュー）。
  Timer? _cutoffTimer;

  /// [_cutoffTimer] を、どの時刻のために仕掛けたか。
  DateTime? _cutoffTimerAt;

  @override
  void dispose() {
    _cutoffTimer?.cancel();
    super.dispose();
  }

  /// 今日の予約枠の印が「−」に変わるいちばん早い時刻
  /// （[SlotAvailability.nextTodayChangeAt]）に、予約できる期間を求め直させる（締切を
  /// 過ぎた予約枠を ◎ のまま、過ぎた時刻を電話の印のまま残さず「−」にする。
  /// #112 要件 15）。同じ時刻で何度呼んでも、仕掛けるのは 1 回だけ。
  void _scheduleCutoffRefresh(Menu menu) {
    final at = ref
        .watch(slotAvailabilityProvider(menu.durationMinutes))
        .value
        ?.nextTodayChangeAt();
    if (at == _cutoffTimerAt) return;
    _cutoffTimer?.cancel();
    _cutoffTimerAt = at;
    if (at == null) return;
    // 待ち時間は、期間を求めた時刻ではなく今の時計から数える（期間を求めたあとで、
    // 空き枠の判定が届いたなどで締切の時刻だけが変わったときに、遅れて鳴らないように）。
    _cutoffTimer = Timer(at.difference(ref.read(clockProvider).now()), () {
      // 鳴ったら、仕掛けた時刻を忘れてから読み直させる。Timer は時計
      // （clockProvider）より少し早く鳴ることがあり、そのときは同じ予約枠がまだ
      // 予約できるので、同じ時刻にタイマーを仕掛け直す（RefreshTimer と同じ）。
      _cutoffTimerAt = null;
      if (mounted) ref.invalidate(bookingPeriodProvider);
    });
  }

  @override
  void didUpdateWidget(DatetimeSelectionPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 内容の確認から戻されたとき（#33 要件 40）は、開いていた画面のまま
    // 新しい日が渡されるので、その日を含む週に替える。
    final date = widget.initialDate;
    if (date != null && date != oldWidget.initialDate) _weekTarget = date;
  }

  void _select(JstDate date, JstTime time) =>
      ref.read(reservationFlowProvider.notifier).selectStartAt(date.at(time));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final draft = ref.watch(reservationFlowProvider);
    final menu = draft.menu;
    // 予約できる期間は、予約の決まりの設定から求める（#112 要件 9・10）。設定を
    // 読めないときは、既定の値で表を作らず、本文の場所に読み込みの失敗と再試行を出す
    // （#112 要件 20）。
    final periodValue = ref.watch(bookingPeriodProvider);
    final period = AsyncSection.showsData(periodValue)
        ? periodValue.requireValue
        : null;
    final BookingWeek? week;
    if (period == null) {
      week = null;
    } else {
      // 開いたまま日付が変わったら、予約できる期間を求め直す（要件 18。当日になった
      // 日を ◎ のまま残さない）。
      callOnDayChange(
        today: period.today,
        now: ref.read(clockProvider).now(),
        onDayChange: () => ref.invalidate(bookingPeriodProvider),
      );
      if (menu != null) _scheduleCutoffRefresh(menu);
      final target =
          _weekTarget ??
          (_weekIndex != null
              ? null
              : widget.initialDate ??
                    switch (draft.startAt) {
                      final startAt? => JstDate.fromInstant(startAt),
                      null => period.first,
                    });
      if (target != null) {
        week = BookingWeek.containing(period, target);
        _weekIndex = week.index;
        _weekTarget = null;
      } else {
        week = BookingWeek.at(period, _weekIndex!);
      }
    }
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
              child: period == null || week == null
                  ? AsyncSection(
                      value: periodValue,
                      onRetry: () => ref.invalidate(bookingRulesProvider),
                      data: (_) => const SizedBox.shrink(),
                    )
                  : _Body(
                      menu: menu,
                      week: week,
                      sameDayCutoffHours: period.sameDayCutoffHours,
                      onWeekChanged: (week) =>
                          setState(() => _weekIndex = week.index),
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
/// 表が失敗・読み込み中の表示のとき（前の値が残っていても）も、選んでいないことにする。
DateTime? _bookableSelection(WidgetRef ref, Menu menu) {
  final startAt = ref.watch(reservationFlowProvider.select((d) => d.startAt));
  final value = ref.watch(slotAvailabilityProvider(menu.durationMinutes));
  if (startAt == null || !AsyncSection.showsData(value)) return null;
  final availability = value.requireValue;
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
    required this.sameDayCutoffHours,
    required this.onWeekChanged,
    required this.onSelect,
  });

  final Menu menu;
  final BookingWeek week;

  /// 当日予約の締切（`null` は受け付けない）。当日の案内の文言を切り替える。
  final int? sameDayCutoffHours;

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
    // 週の表は、表を出すとき（AsyncSection が中身を出すとき）だけ作る。凡例の電話の
    // 印の説明も、同じ表から決める（読み込みの失敗の表示のときに残さない）。
    final grid = AsyncSection.showsData(availability)
        ? WeekGrid.build(week: week, availability: availability.requireValue)
        : null;
    // 表は営業時間のすべての行を並べ、表の中ではスクロールしない。本文全体
    // （帯・週の切り替え・凡例・表・当日の案内）を 1 つにスクロールする。
    return SingleChildScrollView(
      key: DatetimeSelectionKeys.body,
      // 下の欄が MediaQuery の下の余白を受け持つ。通知の高さの余白は、
      // 末尾の SnackBarInsetSpacer が足す。
      padding: AppSizes.pagePadding.copyWith(
        bottom: AppSizes.bookingDateGap,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSizes.bookingDateGap,
        children: [
          _SelectedMenu(menu: menu),
          _WeekNavigator(week: week, onChanged: onWeekChanged),
          // 電話の印の説明は、表に電話の印があるときだけ出す（当日予約を受け付けない
          // ときの今日を含む週で、今日に今より後の空きがあるとき）。
          _Legend(showCallToBook: grid?.hasCallToBook ?? false),
          // 読み込み中・失敗の表示でも、表の部分の高さを空けておく。
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: WeekTable.minHeightOf(context),
            ),
            child: AsyncSection(
              value: availability,
              onRetry: () => _retrySlotAvailability(ref),
              data: (availability) => _Table(
                grid: grid!,
                availability: availability,
                selected: selected,
                onSelect: onSelect,
                onCall: (date, time) => unawaited(
                  _showSameDayCallDialog(context, ref, menu, date.at(time)),
                ),
              ),
            ),
          ),
          // 通知が出ている間も、当日の案内（電話番号）まで通知の上に出せる
          // （#56）。余白の前に列の間隔が入らないよう、当日の案内とまとめる。
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SameDayNotice(cutoffHours: sameDayCutoffHours),
              const SnackBarInsetSpacer(),
            ],
          ),
        ],
      ),
    );
  }
}

/// 選んだメニューの欄（名前と所要時間、「変更」でメニュー選択に戻る、#33 要件 29）。
class _SelectedMenu extends StatelessWidget {
  const _SelectedMenu({required this.menu});

  final Menu menu;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // 地は Material で塗る（Container の地だと、「変更」の波紋が地の下に隠れる）。
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: AppColors.line),
        borderRadius: BorderRadius.circular(AppSizes.selectedMenuRadius),
      ),
      child: Padding(
        padding: AppSizes.selectedMenuPadding,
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
/// 押せないときは、アイコンを補足の色（sub）にする（デザイン案の「前の週」）。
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
        disabledForegroundColor: AppColors.sub,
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
    required this.grid,
    required this.availability,
    required this.selected,
    required this.onSelect,
    required this.onCall,
  });

  final WeekGrid grid;
  final SlotAvailability availability;
  final DateTime? selected;
  final void Function(JstDate date, JstTime time) onSelect;
  final void Function(JstDate date, JstTime time) onCall;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // 今日の電話の印がある週では、空きがないとは言わない（お電話なら予約できる）。
    final message = grid.hasCallToBook
        ? null
        : !availability.hasAnyAvailable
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
        WeekTable(
          grid: grid,
          selected: selected,
          onSelect: onSelect,
          onCall: onCall,
        ),
      ],
    );
  }
}

/// 凡例「◎ 予約できます」「× 予約不可」「休 お休み」「− 受付時間外」
/// （#33 要件 37、デザイン案 BookDate）。
/// [showCallToBook] のときは、電話の印「空きあり（お電話で）」も足す（デザイン案
/// BookDate）。
class _Legend extends StatelessWidget {
  const _Legend({required this.showCallToBook});

  /// 電話の印の説明を出すか（表に電話の印があるとき）。
  final bool showCallToBook;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget item(String mark, TextStyle markStyle, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSizes.legendItemGap,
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
          runSpacing: AppSizes.legendRunGap,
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
            if (showCallToBook)
              Row(
                key: DatetimeSelectionKeys.legendCallToBook,
                mainAxisSize: MainAxisSize.min,
                spacing: AppSizes.legendItemGap,
                children: [
                  const AppIcon(
                    AppIconGlyph.phone,
                    size: AppSizes.legendCallIconSize,
                    color: AppColors.pd,
                  ),
                  Text(l10n.legendCallToBook),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// 当日の電話のダイアログ（当日予約を受け付けないときに、今日の電話の印のますを
/// 押したとき。デザイン案 DialogsUser の D-13）。
///
/// 選んだメニュー [menu] と押したますの開始時刻 [startAt] を出し、お電話で伝えて
/// もらう（アプリから店舗には送らない）。「電話する」で店舗に電話をかける。
Future<void> _showSameDayCallDialog(
  BuildContext context,
  WidgetRef ref,
  Menu menu,
  DateTime startAt,
) async {
  final l10n = AppLocalizations.of(context);
  final phoneNumber = l10n.storePhoneNumber;
  // ダイアログを開いている間に、この画面の部分がなくなる（設定の読み込みの失敗の
  // 表示に替わるなど）ことがあるので、電話をかける処理は待つ前に作っておく。
  final callStore = phoneCaller(ref, phoneNumber);
  final call = await showAppDialog(
    context,
    builder: (context) => AppDialog(
      icon: AppIconGlyph.phone,
      title: l10n.sameDayCallDialogTitle,
      message: l10n.sameDayCallDialogMessage,
      details: [
        (
          label: l10n.sameDayCallDialogMenuLabel,
          value: l10n.menuNameWithDuration(
            menu.name,
            l10n.menuDuration(menu.durationMinutes),
          ),
        ),
        (
          label: l10n.sameDayCallDialogTimeLabel,
          value: l10n.selectedDateTimeValue(
            l10n.monthDayWeekdayOf(JstDate.fromInstant(startAt)),
            formatTime(JstTime.fromInstant(startAt)),
          ),
        ),
      ],
      note: l10n.sameDayCallDialogNote,
      confirmGlyph: AppIconGlyph.phone,
      confirmLabel: l10n.sameDayCallDialogCall(phoneNumber),
      cancelLabel: l10n.sameDayCallDialogClose,
      confirmKey: DatetimeSelectionKeys.callDialogCall,
      cancelKey: DatetimeSelectionKeys.callDialogClose,
    ),
  );
  if (call) await callStore();
}

/// 当日の予約の案内と、電話番号のリンク（#33 要件 37、#112 要件 19）。
///
/// 当日予約を受け付けないときは「当日のご予約は、お電話でお問い合わせください」、
/// 受け付けるときは「当日のご予約は、開始の{n}時間前までアプリで受け付けます」。
/// 電話番号のリンクは、どちらでも出す。
class _SameDayNotice extends ConsumerWidget {
  const _SameDayNotice({required this.cutoffHours});

  /// 当日予約の締切（`null` は受け付けない）。
  final int? cutoffHours;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final phoneNumber = l10n.storePhoneNumber;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSizes.sameDayNoticeGap,
      children: [
        Text(
          switch (cutoffHours) {
            null => l10n.sameDayReservationNotice,
            final hours => l10n.sameDayReservationAcceptedNotice(hours),
          },
          key: DatetimeSelectionKeys.sameDayNotice,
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
              padding: const EdgeInsets.symmetric(
                vertical: AppSizes.phoneLinkVerticalPadding,
              ),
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
  // 期間の範囲は、設定を読み直させる前に取り出しておく。
  final range = ref.read(bookingPeriodProvider).value?.shownRange;
  ref
    ..invalidate(bookingRulesProvider)
    ..invalidate(businessHoursProvider)
    ..invalidate(assignedStaffMemberProvider);
  if (range == null) return;
  ref
    ..invalidate(closedDatesProvider(range))
    ..invalidate(occupiedSlotsProvider(range));
}
