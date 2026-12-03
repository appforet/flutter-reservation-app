import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/async/combine_async.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/refresh_timer.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/staff_home_sizes.dart';
import 'package:reservation_app/core/theme/staff_reservations_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/app_card.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_section_header.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';
import 'package:reservation_app/features/reservation/application/day_slot_sources_provider.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/open_slots.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_counts.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/staff_reservation/presentation/staff_reservation_row.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 管理者のホームの Key（文言の変更で壊れないもの）。
abstract final class StaffHomeKeys {
  /// 右上のログアウト。
  static const logout = Key('staffHome.logout');

  /// 本日の日付。
  static const date = Key('staffHome.date');

  /// 本日の予約の件数・今週の予約の件数・本日の空きの枠数の欄。
  static const todayCount = Key('staffHome.todayCount');
  static const weekCount = Key('staffHome.weekCount');
  static const openSlots = Key('staffHome.openSlots');

  /// 今週の予約の件数・空きの枠数を読み込めなかったときの「再試行」（本日の予約は
  /// 読めているとき）。
  static const statsRetry = Key('staffHome.statsRetry');

  /// 「本日のスケジュール」の右の「予約一覧」。
  static const reservationsLink = Key('staffHome.reservationsLink');

  /// 本日のスケジュールのカードと、予約がないときの文言。
  static const schedule = Key('staffHome.schedule');
  static const empty = Key('staffHome.empty');

  /// 管理メニューの「営業時間・予約枠」「メニューを登録」。
  static const scheduleMenu = Key('staffHome.menu.schedule');
  static const menusMenu = Key('staffHome.menu.menus');

  /// 本日のスケジュールの、[reservationId] の予約の行。
  static Key row(String reservationId) =>
      ValueKey('staffHome.row:$reservationId');

  /// 本日のスケジュールの、[reservationId] の予約の状態の印。
  static Key status(String reservationId) =>
      ValueKey('staffHome.status:$reservationId');
}

/// 管理者のホーム（`/staff/home`。スタッフの最初の画面、#87 要件 13・14・28・29）。
///
/// デザイン案: docs/2-basic-design/design/AdminDashboard.dc.html
///
/// 上から、本日の日付、本日の予約・今週の予約の件数と本日の空きの枠数、本日の
/// スケジュール（予約一覧へ）、管理メニューの「営業時間・予約枠」「メニューを登録」。
/// デザイン案の左上の「利用者画面に戻る」の場所には、ログアウトを置く（要件 14、L6）。
/// 「お店情報の編集」「お知らせを配信」は、後続の Spec で足す（#87 の表）。
class StaffHomePage extends ConsumerStatefulWidget {
  const StaffHomePage({super.key});

  @override
  ConsumerState<StaffHomePage> createState() => _StaffHomePageState();
}

class _StaffHomePageState extends ConsumerState<StaffHomePage>
    with RefreshTimer {
  /// ログアウトの確認やログアウトを待っている間か（続けて押されても 1 回だけにする）。
  bool _logoutInProgress = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // 件数・状態の印・空きの枠数は、同じ時刻で求める（時計は 1 回だけ読む）。
    final now = ref.read(clockProvider).now();
    final today = JstDate.fromInstant(now);
    final week = reservationWeekOf(today);
    // 今週の予約は、スタッフの予約一覧と同じ日付ごとの読み込みを 7 日ぶん使う。
    // 本日の件数とスケジュールは本日の分だけを見て、ほかの日の読み込みを待たない。
    final days = [
      for (final date in week) ref.watch(staffReservationsOnProvider(date)),
    ];
    final todayReservations = days[week.indexOf(today)];
    final weekReservations = combineAsync(
      days,
      () => [for (final day in days) ...day.requireValue],
    );
    final sources = ref.watch(todaySlotSourcesProvider(today));
    // 予約枠は設定の間隔で並べて数え、当日予約を受け付けるときは、締切を過ぎた
    // 予約枠を数えない（#112 要件 18）。
    // 設定を読めないときは、既定の値で数えず、空きの枠数の失敗にする（#112 要件 20）。
    final rules = ref.watch(bookingRulesProvider);
    final cutoffHours = rules.value?.sameDayCutoffHours;
    final openSlots = combineAsync(
      [sources, rules],
      () => openSlotStartsOn(
        date: today,
        now: now,
        hours: sources.requireValue.hours,
        closedDates: sources.requireValue.closedDates,
        occupiedSlotStarts: sources.requireValue.occupiedSlotStarts,
        sameDayCutoffHours: rules.requireValue.sameDayCutoffHours,
        slotIntervalMinutes: rules.requireValue.slotIntervalMinutes,
      ),
    );
    // 開いたまま時間がたったときに描き直す。次のうち、いちばん早いもの:
    // - 本日のいちばん近いこれからの予約の開始時刻（「予約確定」を「来店済み」にする）
    // - 本日のいちばん近い空きの予約枠が数えられなくなる時刻（開始時刻。当日予約を
    //   受け付けるときは、その締切。空きの枠数を減らす）
    // - 次の日本時間の 0:00（本日の日付と件数を求め直す）
    final deadlines = [
      ?_nextStartAt(todayReservations.value ?? const [], now),
      ?openSlots.value?.firstOrNull?.subtract(
        Duration(hours: cutoffHours ?? 0),
      ),
    ]..sort();
    scheduleRefresh(now: now, deadline: deadlines.firstOrNull);
    bool failed(AsyncValue<Object?> value) =>
        value.hasError && !value.isLoading;
    // 本日の予約を読めないときは、スケジュールの場所の失敗と再試行だけを出す
    // （通信できないときに、失敗と再試行を 2 か所に出さない）。本日の予約を読めて
    // いるときだけ、今週の件数・空きの枠数の失敗を件数の下に出す。
    final todayShown = AsyncSection.showsData(todayReservations);
    final weekFailed = todayShown && failed(weekReservations);
    final slotsFailed = todayShown && failed(openSlots);
    const sectionGap = SizedBox(height: StaffHomeSizes.sectionGap);
    const contentGap = SizedBox(height: StaffHomeSizes.sectionContentGap);
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppTopBar(
        title: l10n.staffHomeTitle,
        badge: l10n.adminBadge,
        trailing: _LogoutButton(onPressed: _logout),
      ),
      body: ListView(
        // 下は、MediaQuery の下の余白（下のタブの中では 0）を足す。
        padding: AppSizes.pagePadding.add(
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        ),
        children: [
          _DateHeader(today: today),
          sectionGap,
          _Stats(
            todayCount: todayShown
                ? todayBookedReservationCount(
                    now: now,
                    reservations: todayReservations.requireValue,
                  )
                : null,
            weekCount: AsyncSection.showsData(weekReservations)
                ? thisWeekBookedReservationCount(
                    now: now,
                    reservations: weekReservations.requireValue,
                  )
                : null,
            openSlotCount: AsyncSection.showsData(openSlots)
                ? openSlots.requireValue.length
                : null,
          ),
          if (weekFailed || slotsFailed)
            _StatsLoadFailed(
              weekFailed: weekFailed,
              slotsFailed: slotsFailed,
              onRetry: () => _retry(week: week, today: today),
            ),
          sectionGap,
          AppSectionHeader(
            title: l10n.staffHomeSchedule,
            linkLabel: l10n.reservationsTitle,
            linkKey: StaffHomeKeys.reservationsLink,
            onLinkTap: () => context.go(AppRoutes.staffReservations),
          ),
          contentGap,
          AsyncSection(
            value: todayReservations,
            onRetry: () => _retry(week: week, today: today),
            data: (reservations) => _Schedule(
              // 本日の予約済みの予約（来店済みを含む）。件数の「本日の予約」と同じものを、
              // 開始時刻の順に並べる（並べ替えはリポジトリが行う）。
              reservations: [
                for (final reservation in reservations)
                  if (reservation.status == ReservationStatus.booked)
                    reservation,
              ],
              now: now,
            ),
          ),
          sectionGap,
          AppSectionHeader(title: l10n.staffHomeAdminMenu),
          contentGap,
          const _AdminMenu(),
          // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
          const SnackBarInsetSpacer(),
        ],
      ),
    );
  }

  /// [reservations] のうち、いちばん近い「これからの予約」の開始時刻。なければ `null`。
  DateTime? _nextStartAt(List<Reservation> reservations, DateTime now) {
    DateTime? next;
    for (final reservation in reservations) {
      if (reservationDisplayStatusOf(reservation, now: now) ==
              ReservationDisplayStatus.upcoming &&
          (next == null || reservation.startAt.isBefore(next))) {
        next = reservation.startAt;
      }
    }
    return next;
  }

  /// 今週の予約と、空きの枠数に使うものを読み直す（どちらの「再試行」も）。
  /// 通信できないときはどれも読めていないので、1 回ですべてを読み直す。
  void _retry({required List<JstDate> week, required JstDate today}) {
    for (final date in week) {
      ref.invalidate(staffReservationsOnProvider(date));
    }
    ref
      ..invalidate(bookingRulesProvider)
      ..invalidate(businessHoursProvider)
      ..invalidate(todayClosedDatesSource(today))
      ..invalidate(assignedStaffMemberProvider)
      ..invalidate(occupiedSlotsOnProvider(today));
  }

  Future<void> _logout() async {
    if (_logoutInProgress) return;
    _logoutInProgress = true;
    try {
      await logout(context, ref);
    } finally {
      // ログアウトしたあとは、行き先の振り分けでこの画面がなくなっている。
      if (mounted) _logoutInProgress = false;
    }
  }
}

/// 右上のログアウト（デザイン案の「利用者画面に戻る」の場所と形。アイコンは
/// マイページのログアウトと同じ）。押すと確認を出す（#87 要件 32）。
class _LogoutButton extends StatelessWidget {
  const _LogoutButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    key: StaffHomeKeys.logout,
    tooltip: AppLocalizations.of(context).logout,
    onPressed: onPressed,
    icon: const AppIcon(AppIconGlyph.logout),
    iconSize: AppSizes.topBarIconSize,
    color: AppColors.ink,
    style: IconButton.styleFrom(
      minimumSize: const Size.square(AppSizes.tapTarget),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(AppSizes.topBarButtonRadius),
        ),
      ),
    ),
  );
}

/// 「本日」と本日の日付「11月20日（金）」。
class _DateHeader extends StatelessWidget {
  const _DateHeader({required this.today});

  final JstDate today;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: StaffHomeSizes.dateGap,
      children: [
        Text(
          l10n.staffHomeToday,
          style: const TextStyle(
            fontSize: StaffHomeSizes.dateLabelFontSize,
            color: AppColors.sub,
          ),
        ),
        Text(
          l10n.monthDayWeekdayOf(today),
          key: StaffHomeKeys.date,
          style: const TextStyle(
            fontFamily: AppFonts.heading,
            fontFamilyFallback: AppFonts.headingFallback,
            fontSize: StaffHomeSizes.dateFontSize,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }
}

/// 本日の予約・今週の予約の件数と、本日の空きの枠数の 3 つの欄。
///
/// まだ読み込んでいない・読み込めなかった数は、数の代わりに「-」を出す。
class _Stats extends StatelessWidget {
  const _Stats({
    required this.todayCount,
    required this.weekCount,
    required this.openSlotCount,
  });

  final int? todayCount;
  final int? weekCount;
  final int? openSlotCount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: StaffHomeSizes.statGap,
        children: [
          Expanded(
            child: _Stat(
              key: StaffHomeKeys.todayCount,
              label: l10n.staffHomeTodayCount,
              value: todayCount,
              unit: l10n.staffHomeCountUnit,
            ),
          ),
          Expanded(
            child: _Stat(
              key: StaffHomeKeys.weekCount,
              label: l10n.staffHomeWeekCount,
              value: weekCount,
              unit: l10n.staffHomeCountUnit,
            ),
          ),
          Expanded(
            child: _Stat(
              key: StaffHomeKeys.openSlots,
              label: l10n.staffHomeOpenSlots,
              value: openSlotCount,
              unit: l10n.staffHomeSlotUnit,
            ),
          ),
        ],
      ),
    );
  }
}

/// 数の欄の 1 つ。見出しと、数（pd の太字）と単位。
class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.unit,
    super.key,
  });

  final String label;

  /// 数。`null` なら「-」を出す（単位は出さない）。
  final int? value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final value = this.value;
    final shown = value == null ? l10n.staffHomeNoValue : '$value$unit';
    // 欄ごとに 1 つにまとめて読む（見出し・数・単位を別々に読まない）。
    return Semantics(
      container: true,
      label: l10n.staffHomeStatLabel(label, shown),
      excludeSemantics: true,
      child: AppCard(
        padding: StaffHomeSizes.statPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: StaffHomeSizes.statInnerGap,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: StaffHomeSizes.statLabelFontSize,
                color: AppColors.sub,
              ),
            ),
            // 文字を大きくしたときは、欄の幅に収まるまで数を縮める（3 つを 1 行に
            // 並べるので、欄の幅は広げられない）。
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: StaffHomeSizes.statUnitGap,
                children: [
                  Text(
                    value == null ? l10n.staffHomeNoValue : '$value',
                    style: const TextStyle(
                      fontSize: StaffHomeSizes.statValueFontSize,
                      fontWeight: FontWeight.w700,
                      color: AppColors.pd,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (value != null)
                    Text(
                      unit,
                      style: const TextStyle(
                        fontSize: StaffHomeSizes.statUnitFontSize,
                        color: AppColors.sub,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 本日の予約は読めていて、今週の予約の件数・空きの枠数を読み込めなかったときの
/// 「今週の予約の件数を読み込めませんでした」「空きの枠数を読み込めませんでした」と
/// 「再試行」。件数とスケジュールは出したままにする（スタッフの予約一覧と同じ）。
class _StatsLoadFailed extends StatelessWidget {
  const _StatsLoadFailed({
    required this.weekFailed,
    required this.slotsFailed,
    required this.onRetry,
  });

  final bool weekFailed;
  final bool slotsFailed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const style = TextStyle(
      fontSize: StaffHomeSizes.statLabelFontSize,
      color: AppColors.sub,
    );
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (weekFailed) Text(l10n.staffHomeWeekLoadFailed, style: style),
            if (slotsFailed) Text(l10n.staffSlotsLoadFailed, style: style),
          ],
        ),
        TextButton(
          key: StaffHomeKeys.statsRetry,
          onPressed: onRetry,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.pd,
            minimumSize: const Size(0, AppSizes.tapTarget),
          ),
          child: Text(l10n.retry),
        ),
      ],
    );
  }
}

/// 本日のスケジュール。予約がないときは「本日の予約はありません」。
class _Schedule extends StatelessWidget {
  const _Schedule({required this.reservations, required this.now});

  /// 本日の予約済みの予約（開始時刻の順）。
  final List<Reservation> reservations;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    if (reservations.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          vertical: StaffReservationsSizes.emptyVerticalPadding,
        ),
        child: Text(
          AppLocalizations.of(context).staffHomeNoReservations,
          key: StaffHomeKeys.empty,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: StaffReservationsSizes.emptyFontSize,
            color: AppColors.sub,
          ),
        ),
      );
    }
    return AppCard(
      key: StaffHomeKeys.schedule,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (index, reservation) in reservations.indexed) ...[
            if (index > 0)
              const Divider(
                height: AppSizes.dividerThickness,
                thickness: AppSizes.dividerThickness,
                indent: StaffReservationsSizes.rowDividerIndent,
                color: AppColors.line,
              ),
            StaffReservationRow(
              key: StaffHomeKeys.row(reservation.id),
              reservation: reservation,
              status: reservationDisplayStatusOf(reservation, now: now),
              statusKey: StaffHomeKeys.status(reservation.id),
            ),
          ],
        ],
      ),
    );
  }
}

/// 管理メニューの「営業時間・予約枠」「メニューを登録」の 2 つのボタン。
class _AdminMenu extends StatelessWidget {
  const _AdminMenu();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: StaffHomeSizes.menuGap,
        children: [
          Expanded(
            child: _AdminMenuButton(
              key: StaffHomeKeys.scheduleMenu,
              glyph: AppIconGlyph.clock,
              label: l10n.scheduleTitle,
              onTap: () => context.go(AppRoutes.staffSchedule),
            ),
          ),
          Expanded(
            child: _AdminMenuButton(
              key: StaffHomeKeys.menusMenu,
              glyph: AppIconGlyph.plus,
              label: l10n.staffHomeMenuRegister,
              onTap: () => context.go(AppRoutes.staffMenus),
            ),
          ),
        ],
      ),
    );
  }
}

/// 管理メニューの 1 つのボタン。soft の地のアイコンと、太字の名前。
class _AdminMenuButton extends StatelessWidget {
  const _AdminMenuButton({
    required this.glyph,
    required this.label,
    required this.onTap,
    super.key,
  });

  final AppIconGlyph glyph;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: AppCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: StaffHomeSizes.menuMinHeight,
        ),
        child: Padding(
          padding: const EdgeInsets.all(StaffHomeSizes.menuPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: StaffHomeSizes.menuInnerGap,
            children: [
              SizedBox.square(
                dimension: StaffHomeSizes.menuIconBoxSize,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    color: AppColors.soft,
                    borderRadius: BorderRadius.all(
                      Radius.circular(StaffHomeSizes.menuIconBoxRadius),
                    ),
                  ),
                  child: Center(
                    child: AppIcon(
                      glyph,
                      size: StaffHomeSizes.menuIconSize,
                      color: AppColors.pd,
                    ),
                  ),
                ),
              ),
              Text(
                label,
                style: const TextStyle(
                  fontSize: StaffHomeSizes.menuFontSize,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
