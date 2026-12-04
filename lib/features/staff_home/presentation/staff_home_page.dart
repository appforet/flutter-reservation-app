import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import 'package:reservation_app/features/staff_home/presentation/staff_home_view_model.dart';
import 'package:reservation_app/features/staff_reservation/presentation/staff_reservation_row.dart';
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

class _StaffHomePageState extends ConsumerState<StaffHomePage> {
  /// ログアウトの確認やログアウトを待っている間か（続けて押されても 1 回だけにする）。
  bool _logoutInProgress = false;

  /// アプリが前面に戻ったことを知るためのもの。
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Android では、端末のスリープ中に Timer が進まない。前面に戻ったら、その時点の
    // 時刻で求め直させ、タイマーも仕掛け直させる（#202 要件 18）。
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (mounted) ref.read(staffHomeViewModelProvider.notifier).refresh();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(staffHomeViewModelProvider);
    final viewModel = ref.read(staffHomeViewModelProvider.notifier);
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
          _DateHeader(today: state.today),
          sectionGap,
          _Stats(
            todayCount: state.todayCount,
            weekCount: state.weekCount,
            openSlotCount: state.openSlotCount,
          ),
          if (state.weekFailed || state.slotsFailed)
            _StatsLoadFailed(
              weekFailed: state.weekFailed,
              slotsFailed: state.slotsFailed,
              onRetry: viewModel.retry,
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
            value: state.schedule,
            onRetry: viewModel.retry,
            data: (items) => _Schedule(items: items),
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

  /// ログアウトの確認を出し、「ログアウト」を選んだらログアウトする（#87 要件 32）。
  Future<void> _logout() async {
    if (_logoutInProgress) return;
    _logoutInProgress = true;
    // 確認を待つ間にこの画面がなくなることがあるので、先に取り出しておく。
    final viewModel = ref.read(staffHomeViewModelProvider.notifier);
    try {
      await confirmAndLogout(
        context,
        anonymous: viewModel.isAnonymousOrUnknown,
        logout: viewModel.logout,
      );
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
  const _Schedule({required this.items});

  /// 本日の予約済みの予約（開始時刻の順）。
  final List<StaffHomeScheduleItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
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
          for (final (index, item) in items.indexed) ...[
            if (index > 0)
              const Divider(
                height: AppSizes.dividerThickness,
                thickness: AppSizes.dividerThickness,
                indent: StaffReservationsSizes.rowDividerIndent,
                color: AppColors.line,
              ),
            StaffReservationRow(
              key: StaffHomeKeys.row(item.reservation.id),
              reservation: item.reservation,
              status: item.status,
              statusKey: StaffHomeKeys.status(item.reservation.id),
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
