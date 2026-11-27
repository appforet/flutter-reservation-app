import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/async/combine_async.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/day_change_timer.dart';
import 'package:reservation_app/core/clock/refresh_timer.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/home_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/app_brand_mark.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_section_header.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/single_navigation.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/home/domain/weekly_hours.dart';
import 'package:reservation_app/features/home/presentation/home_providers.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_placeholder.dart';
import 'package:reservation_app/features/reservation/application/day_slot_sources_provider.dart';
import 'package:reservation_app/features/reservation/application/signed_in_customer_reservations_provider.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/customer_reservation_list.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/open_slots.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// ホームの Key（文言の変更で壊れないもの）。
abstract final class HomeKeys {
  /// お名前。
  static const customerName = Key('home.customerName');

  /// 次回のご予約の部分。「再試行」は、この中の `AsyncSectionKeys.retry`。
  static const nextReservationSection = Key('home.nextReservationSection');

  /// 次回のご予約のカード（これからの予約があるとき）。
  static const nextReservation = Key('home.nextReservation');

  /// 「予約内容を確認」。
  static const viewReservation = Key('home.viewReservation');

  /// これからの予約がないときの次回のご予約のカード。
  static const noNextReservation = Key('home.noNextReservation');

  /// 「予約する」のカード。
  static const reserve = Key('home.reserve');

  /// 今日の空き時間の部分。「再試行」は、この中の `AsyncSectionKeys.retry`。
  static const todaySlotsSection = Key('home.todaySlotsSection');

  /// 今日の空き時間の、[startAt] に始まる予約枠の札。
  static Key todaySlot(DateTime startAt) =>
      ValueKey('home.todaySlot:${startAt.toUtc().toIso8601String()}');

  /// 今日の空き時間の「すべて見る」。
  static const todaySlotsSeeAll = Key('home.todaySlotsSeeAll');

  /// 今日の空き時間の下の「当日のご予約は、お電話でお受けします」。
  static const todaySlotsNote = Key('home.todaySlotsNote');

  /// 空きの予約枠がないときの「今日の空き時間はありません」。
  static const noTodaySlots = Key('home.noTodaySlots');

  /// メニューのカード。
  static Key menuCard(String menuId) => ValueKey('home.menuCard:$menuId');

  /// メニューの「一覧」。
  static const menuList = Key('home.menuList');

  /// メニューの部分。「再試行」は、この中の `AsyncSectionKeys.retry`。
  static const menuSection = Key('home.menuSection');

  /// 公開中のメニューがないときの「現在予約できるメニューはありません」。
  static const noMenus = Key('home.noMenus');

  /// お店の情報・アクセスのカード。
  static const shopInfo = Key('home.shopInfo');

  /// お店の情報のカードの営業時間・定休日の要約。
  static const hoursSummary = Key('home.hoursSummary');

  /// 営業時間の読み込み中・失敗の表示（お店の情報のカードの下）。「再試行」は、この中の
  /// `AsyncSectionKeys.retry`。
  static const hoursSection = Key('home.hoursSection');
}

/// お客さんのホーム（`/home`、#87 の表の「ホーム」、ユーザーストーリー 2）。
///
/// 上から、あいさつとお名前・次回のご予約・「予約する」・今日の空き時間・メニュー・
/// お店の情報とアクセスを並べる。お知らせのベルとお知らせの欄、お店の写真は出さない
/// （後続の Spec で足す）。
///
/// 今日の空き時間（要件 27・28）は、30 分の予約枠ごとに数え、時刻と「すべて見る」は
/// メニュー選択（`/reserve`）に進む（日時選択はメニューを選ぶまで開けない）。
/// 開いたまま、空きの予約枠や次回のご予約の開始時刻を過ぎたら描き直し、日付が
/// 変わったら今日の範囲を求め直す。
///
/// デザイン案: docs/design/Home.dc.html
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage>
    with SingleNavigation, DayChangeTimer, RefreshTimer {
  /// [menu] を選んだ状態で、「予約する」タブの日時選択を開く（#33 要件 11）。
  ///
  /// ホームは予約の流れの状態をさわらず、メニューの ID を URL で渡す。予約の機能が
  /// そのメニューを選び、日時選択に進む（要件 66、技術的な決定 25）。
  void _openMenu(Menu menu) =>
      navigateOnce(() => context.go(AppRoutes.reserveWithMenu(menu.id)));

  /// 「予約する」タブのメニュー選択に、最初から進む（マイページの「予約する」と同じ）。
  void _startReservation() => navigateOnce(() {
    ref.invalidate(reservationFlowProvider);
    context.go(AppRoutes.reserve);
  });

  void _openDetail(Reservation reservation) => navigateOnce(
    () => context.go(AppRoutes.reservationDetail(reservation.id)),
  );

  void _openShop() => navigateOnce(() => context.go(AppRoutes.shop));

  @override
  Widget build(BuildContext context) {
    final clock = ref.read(clockProvider);
    final now = clock.now();
    final today = ref.watch(homeClosedDaysRangeProvider).from;
    // 開いたまま日付が変わったら、今日から求める範囲（休業日の範囲・今日の空き時間）を
    // 求め直す（#33 要件 10。昨日の休業日・空き時間を出し続けない）。
    callOnDayChange(
      today: today,
      now: now,
      onDayChange: () => ref.invalidate(homeClosedDaysRangeProvider),
    );
    final nextReservation = ref
        .watch(signedInCustomerReservationsProvider)
        .whenData(
          (reservations) => CustomerReservationList.split(
            reservations,
            now: now,
          ).upcoming.firstOrNull,
        );
    // スリープ中は日付の変わり目のタイマーが進まないので、前面に戻ったとき
    // （RefreshTimer の描き直し）に、読んである範囲の今日と時計の今日がずれていることが
    // ある。そのときは前の日の記録で数えず、読み込み中にして範囲を求め直す。
    final isStaleDay = JstDate.fromInstant(now) != today;
    if (isStaleDay) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.invalidate(homeClosedDaysRangeProvider);
      });
    }
    final sources = ref.watch(todaySlotSourcesProvider(today));
    // 当日予約の締切と予約枠の間隔（#112 要件 18・19）。読めないときは、今日の空き時間を
    // 既定の値で数えず、その欄の失敗と再試行にする（#112 要件 20）。
    final rules = ref.watch(bookingRulesProvider);
    final cutoffHours = rules.value?.sameDayCutoffHours;
    final openSlots = isStaleDay
        ? const AsyncLoading<List<DateTime>>()
        : combineAsync(
            [sources, rules],
            () => todayOpenSlotStarts(
              clock: clock,
              hours: sources.requireValue.hours,
              closedDates: sources.requireValue.closedDates,
              occupiedSlotStarts: sources.requireValue.occupiedSlotStarts,
              sameDayCutoffHours: rules.requireValue.sameDayCutoffHours,
              slotIntervalMinutes: rules.requireValue.slotIntervalMinutes,
            ),
          );
    // 開いたまま、次回のご予約の開始時刻や、いちばん早い空きの予約枠が数えられなく
    // なる時刻（開始時刻。当日予約を受け付けるときは、その締切）を過ぎたら描き直す
    // （過ぎた予約・予約枠を出し続けない）。
    final deadlines = [
      ?nextReservation.value?.startAt,
      ?openSlots.value?.firstOrNull?.subtract(
        Duration(hours: cutoffHours ?? 0),
      ),
    ]..sort();
    scheduleRefresh(now: now, deadline: deadlines.firstOrNull);

    const gap = SizedBox(height: HomeSizes.sectionGap);
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: const _HomeHeader(),
      body: SingleChildScrollView(
        // 下は、MediaQuery の下の余白（下のタブの中では 0）を足す。メニューのカードの
        // 横の並びは画面の端まで出すので、左右の余白は部分ごとに付ける。
        padding: EdgeInsets.only(
          top: HomeSizes.bodyPadding.top,
          bottom:
              HomeSizes.bodyPadding.bottom +
              MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Padded(_Greeting()),
            gap,
            _Padded(
              KeyedSubtree(
                key: HomeKeys.nextReservationSection,
                child: AsyncSection(
                  value: nextReservation,
                  onRetry: () => ref.invalidate(customerReservationsProvider),
                  data: (reservation) => _NextReservationCard(
                    reservation: reservation,
                    onOpen: _openDetail,
                  ),
                ),
              ),
            ),
            gap,
            _Padded(_ReserveCard(onTap: _startReservation)),
            gap,
            _TodaySlotsSection(
              openSlots: openSlots,
              // 当日予約を受け付けるときは、お電話の一言は出さない（#112 要件 19）。
              showPhoneNote: cutoffHours == null,
              onRetry: () => retryTodaySlotSources(ref, today),
              onOpen: _startReservation,
            ),
            gap,
            _MenuSection(onOpen: _openMenu, onList: _startReservation),
            gap,
            _Padded(_ShopInfoCard(onTap: _openShop)),
            // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
            const SnackBarInsetSpacer(),
          ],
        ),
      ),
    );
  }
}

/// 本文の左右の余白を付ける。
class _Padded extends StatelessWidget {
  const _Padded(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: HomeSizes.bodyHorizontalPadding,
    ),
    child: child,
  );
}

/// 上部（お店の印と店名）。お知らせのベルは出さない（お知らせの Spec で足す）。
class _HomeHeader extends StatelessWidget implements PreferredSizeWidget {
  const _HomeHeader();

  @override
  Size get preferredSize => const Size.fromHeight(AppSizes.topBarHeight);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Material(
      color: AppColors.bg,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: HomeSizes.headerPadding,
          child: Row(
            spacing: HomeSizes.brandGap,
            children: [
              const AppBrandMark(size: HomeSizes.brandMarkSize),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.storeName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppFonts.heading,
                      fontFamilyFallback: AppFonts.headingFallback,
                      fontSize: HomeSizes.brandNameFontSize,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 「こんにちは」とお名前。
class _Greeting extends ConsumerWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final name = switch (ref.watch(appSessionProvider)) {
      SignedIn(:final user) => customerNameOf(user.displayName).trim(),
      _ => '',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: HomeSizes.greetingGap,
      children: [
        Text(
          l10n.homeGreeting,
          style: const TextStyle(
            fontSize: HomeSizes.greetingFontSize,
            color: AppColors.sub,
          ),
        ),
        Text(
          name.isEmpty
              ? l10n.homeCustomerNameUnknown
              : l10n.homeCustomerName(name),
          key: HomeKeys.customerName,
          style: const TextStyle(
            fontFamily: AppFonts.heading,
            fontFamilyFallback: AppFonts.headingFallback,
            fontSize: HomeSizes.customerNameFontSize,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }
}

/// 次回のご予約（これからの予約のうち、いちばん近いもの）。[reservation] が
/// `null` なら、同じカードで「次回のご予約はありません」を出す。
class _NextReservationCard extends StatelessWidget {
  const _NextReservationCard({required this.reservation, required this.onOpen});

  final Reservation? reservation;
  final ValueChanged<Reservation> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final reservation = this.reservation;
    const onPrimary = TextStyle(color: AppColors.onp);
    final heading = Opacity(
      opacity: HomeSizes.nextReservationHeadingOpacity,
      child: Text(
        l10n.homeNextReservationHeading,
        style: const TextStyle(
          fontSize: HomeSizes.nextReservationHeadingFontSize,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    return Container(
      key: reservation == null
          ? HomeKeys.noNextReservation
          : HomeKeys.nextReservation,
      padding: HomeSizes.featureCardPadding,
      decoration: const BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.all(
          Radius.circular(HomeSizes.featureCardRadius),
        ),
      ),
      child: DefaultTextStyle.merge(
        style: onPrimary,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: HomeSizes.nextReservationGap,
          children: reservation == null
              ? [
                  heading,
                  Text(
                    l10n.homeNoNextReservation,
                    style: const TextStyle(
                      fontSize: HomeSizes.nextReservationMenuFontSize,
                    ),
                  ),
                ]
              : [
                  Row(
                    spacing: AppSizes.buttonIconGap,
                    children: [
                      Expanded(child: heading),
                      Flexible(
                        child: _OnPrimaryBadge(label: l10n.upcomingBadge),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: HomeSizes.nextReservationLineGap,
                    children: [
                      Text(
                        l10n.homeNextReservationWhen(
                          l10n.monthDayWeekdayOf(
                            JstDate.fromInstant(reservation.startAt),
                          ),
                          formatTime(JstTime.fromInstant(reservation.startAt)),
                        ),
                        style: const TextStyle(
                          fontFamily: AppFonts.heading,
                          fontFamilyFallback: AppFonts.headingFallback,
                          fontSize: HomeSizes.nextReservationWhenFontSize,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        l10n.reservationMenuWithDuration(
                          reservation.menuName,
                          reservation.durationMinutes,
                        ),
                        style: const TextStyle(
                          fontSize: HomeSizes.nextReservationMenuFontSize,
                        ),
                      ),
                    ],
                  ),
                  _ViewReservationButton(onTap: () => onOpen(reservation)),
                ],
        ),
      ),
    );
  }
}

/// メインの色の地に置く札（「予約確定」。白の地に濃い緑の文字）。
class _OnPrimaryBadge extends StatelessWidget {
  const _OnPrimaryBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: Container(
      padding: HomeSizes.nextReservationBadgePadding,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.all(
          Radius.circular(HomeSizes.nextReservationBadgeRadius),
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: AppSizes.badgeFontSize,
          fontWeight: FontWeight.w700,
          color: AppColors.pd,
        ),
      ),
    ),
  );
}

/// 「予約内容を確認」（予約詳細を開く）。
class _ViewReservationButton extends StatelessWidget {
  const _ViewReservationButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const radius = BorderRadius.all(
      Radius.circular(HomeSizes.viewReservationRadius),
    );
    return Semantics(
      button: true,
      child: Material(
        color: AppColors.onp.withValues(
          alpha: HomeSizes.viewReservationFillOpacity,
        ),
        borderRadius: radius,
        child: InkWell(
          key: HomeKeys.viewReservation,
          onTap: onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: HomeSizes.viewReservationIconGap,
              children: [
                Flexible(
                  child: Text(
                    l10n.homeViewReservation,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: HomeSizes.viewReservationFontSize,
                      fontWeight: FontWeight.w700,
                      color: AppColors.onp,
                    ),
                  ),
                ),
                const AppIcon(
                  AppIconGlyph.chevronRight,
                  size: HomeSizes.viewReservationIconSize,
                  color: AppColors.onp,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 「予約する」のカード（メニュー選択に、最初から進む）。
class _ReserveCard extends StatelessWidget {
  const _ReserveCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const radius = BorderRadius.all(
      Radius.circular(HomeSizes.featureCardRadius),
    );
    return Semantics(
      button: true,
      child: Material(
        color: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: AppColors.primary,
            width: HomeSizes.reserveCardBorderWidth,
          ),
        ),
        child: InkWell(
          key: HomeKeys.reserve,
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: HomeSizes.featureCardPadding,
            child: Row(
              spacing: HomeSizes.reserveCardGap,
              children: [
                const DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.soft,
                    borderRadius: BorderRadius.all(
                      Radius.circular(HomeSizes.reserveIconBoxRadius),
                    ),
                  ),
                  child: SizedBox.square(
                    dimension: HomeSizes.reserveIconBoxSize,
                    child: Center(
                      child: AppIcon(
                        AppIconGlyph.calendar,
                        size: HomeSizes.reserveIconSize,
                        color: AppColors.pd,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: HomeSizes.reserveTextGap,
                    children: [
                      Text(
                        l10n.reserveTitle,
                        style: const TextStyle(
                          fontFamily: AppFonts.heading,
                          fontFamilyFallback: AppFonts.headingFallback,
                          fontSize: HomeSizes.reserveTitleFontSize,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        l10n.homeReserveSubtitle,
                        style: const TextStyle(
                          fontSize: HomeSizes.reserveSubtitleFontSize,
                          color: AppColors.sub,
                        ),
                      ),
                    ],
                  ),
                ),
                const AppIcon(
                  AppIconGlyph.chevronRight,
                  size: HomeSizes.reserveChevronSize,
                  color: AppColors.pd,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 今日の空き時間（#87 要件 27・28）。空きの予約枠の開始時刻を、早い順に横に並べる。
/// 時刻と「すべて見る」は、メニュー選択に進む（[onOpen]）。
class _TodaySlotsSection extends StatelessWidget {
  const _TodaySlotsSection({
    required this.openSlots,
    required this.showPhoneNote,
    required this.onRetry,
    required this.onOpen,
  });

  /// 空きの予約枠の開始時刻（早い順）。
  final AsyncValue<List<DateTime>> openSlots;

  /// 「当日のご予約は、お電話でお受けします」を出すか（当日予約を受け付けないとき）。
  final bool showPhoneNote;
  final VoidCallback onRetry;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: HomeSizes.sectionContentGap,
      children: [
        _Padded(
          AppSectionHeader(
            title: l10n.homeTodaySlotsHeading,
            linkLabel: l10n.homeSeeAll,
            linkKey: HomeKeys.todaySlotsSeeAll,
            onLinkTap: onOpen,
          ),
        ),
        KeyedSubtree(
          key: HomeKeys.todaySlotsSection,
          child: AsyncSection(
            value: openSlots,
            onRetry: onRetry,
            data: (slots) => slots.isEmpty
                ? _Padded(
                    _EmptyText(
                      key: HomeKeys.noTodaySlots,
                      text: l10n.homeNoTodaySlots,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: HomeSizes.slotNoteGap,
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: HomeSizes.bodyHorizontalPadding,
                        ),
                        child: Row(
                          spacing: HomeSizes.slotGap,
                          children: [
                            for (final startAt in slots)
                              _SlotChip(
                                key: HomeKeys.todaySlot(startAt),
                                time: formatTime(JstTime.fromInstant(startAt)),
                                onTap: onOpen,
                              ),
                          ],
                        ),
                      ),
                      // 当日予約を受け付けないときは、時刻を押しても今日の枠は選べない
                      // （PR #120 のレビュー）。当日の予約の受け方を添える。受け付ける
                      // ときは出さない（#112 要件 19）。
                      if (showPhoneNote)
                        _Padded(
                          Text(
                            l10n.homeTodaySlotsNote,
                            key: HomeKeys.todaySlotsNote,
                            style: const TextStyle(
                              fontSize: HomeSizes.slotNoteFontSize,
                              color: AppColors.sub,
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

/// 今日の空き時間の、時刻と「◎」の札。
class _SlotChip extends StatelessWidget {
  const _SlotChip({required this.time, required this.onTap, super.key});

  final String time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const radius = BorderRadius.all(Radius.circular(HomeSizes.slotRadius));
    return Semantics(
      button: true,
      label: l10n.homeTodaySlotLabel(time),
      // 中の文字（時刻と「◎」）は読まず、1 つのボタンとして読む。中の InkWell の
      // 押す操作も外れるので、ここで渡す。
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: AppColors.line),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: HomeSizes.slotMinWidth),
            child: Padding(
              padding: HomeSizes.slotPadding,
              child: Column(
                spacing: HomeSizes.slotLineGap,
                children: [
                  Text(
                    time,
                    style: const TextStyle(
                      fontSize: HomeSizes.slotTimeFontSize,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    l10n.homeTodaySlotMark,
                    style: const TextStyle(
                      fontSize: HomeSizes.slotMarkFontSize,
                      height: HomeSizes.slotMarkLineHeight,
                      color: AppColors.pd,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 中身がないときの文字（「今日の空き時間はありません」など。デザイン案にない状態）。
class _EmptyText extends StatelessWidget {
  const _EmptyText({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: HomeSizes.emptyFontSize,
      color: AppColors.sub,
    ),
  );
}

/// メニュー（公開中のもの、メニュー選択と同じ順）のカードの横の並び。
/// カードはそのメニューを選んで日時選択に（[onOpen]）、「一覧」はメニュー選択に
/// （[onList]）進む。
class _MenuSection extends ConsumerWidget {
  const _MenuSection({required this.onOpen, required this.onList});

  final ValueChanged<Menu> onOpen;
  final VoidCallback onList;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: HomeSizes.sectionContentGap,
      children: [
        _Padded(
          AppSectionHeader(
            title: l10n.homeMenuHeading,
            linkLabel: l10n.homeMenuList,
            linkKey: HomeKeys.menuList,
            onLinkTap: onList,
          ),
        ),
        KeyedSubtree(
          key: HomeKeys.menuSection,
          child: AsyncSection(
            value: ref.watch(publishedMenusProvider),
            onRetry: () => ref.invalidate(publishedMenusProvider),
            data: (menus) => menus.isEmpty
                ? _Padded(
                    _EmptyText(
                      key: HomeKeys.noMenus,
                      text: l10n.noMenusAvailable,
                    ),
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: HomeSizes.bodyHorizontalPadding,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: HomeSizes.menuCardGap,
                      children: [
                        for (final menu in menus)
                          _MenuCard(
                            key: HomeKeys.menuCard(menu.id),
                            menu: menu,
                            onTap: () => onOpen(menu),
                          ),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// メニューのカード（画像の枠・名前・所要時間と料金）。
class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.menu, required this.onTap, super.key});

  final Menu menu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const radius = BorderRadius.all(
      Radius.circular(HomeSizes.menuImageRadius),
    );
    // InkWell の波紋は、包む Material に描かれる。包まないと、下の Scaffold に描かれ、
    // 画像の枠に隠れて見えない。
    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: SizedBox(
            width: HomeSizes.menuCardWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: HomeSizes.menuCardInnerGap,
              children: [
                const MenuImagePlaceholder(
                  width: HomeSizes.menuCardWidth,
                  height: HomeSizes.menuImageHeight,
                  borderRadius: radius,
                  size: MenuImagePlaceholderSize.large,
                ),
                Text(
                  menu.name,
                  style: const TextStyle(
                    fontSize: HomeSizes.menuNameFontSize,
                    height: HomeSizes.menuNameLineHeight,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                Text(
                  l10n.menuOptionSummary(
                    l10n.menuDuration(menu.durationMinutes),
                    menu.priceYen,
                  ),
                  style: const TextStyle(
                    fontSize: HomeSizes.menuSummaryFontSize,
                    color: AppColors.sub,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// お店の情報・アクセスのカード（営業時間と定休日。押すとお店の画面に進む）。
/// お店の写真（「外観」の枠）は出さない（お店情報の Spec で足す）。
class _ShopInfoCard extends ConsumerWidget {
  const _ShopInfoCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    const radius = BorderRadius.all(Radius.circular(HomeSizes.shopCardRadius));
    // 要約に要るのは毎週の営業時間だけなので、休業日は待たない。
    final hours = ref.watch(businessHoursProvider);
    final showsHours = AsyncSection.showsData(hours);
    final card = Semantics(
      button: true,
      child: Material(
        color: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: AppColors.line),
        ),
        child: InkWell(
          key: HomeKeys.shopInfo,
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: HomeSizes.shopCardPadding,
            child: Row(
              spacing: HomeSizes.shopCardGap,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: HomeSizes.shopCardTextGap,
                    children: [
                      Text(
                        l10n.homeShopInfoTitle,
                        style: const TextStyle(
                          fontSize: HomeSizes.shopCardTitleFontSize,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      if (showsHours)
                        Text(
                          _hoursSummary(
                            l10n,
                            WeeklyHours.of(hours.requireValue),
                          ),
                          key: HomeKeys.hoursSummary,
                          style: const TextStyle(
                            fontSize: HomeSizes.shopCardDetailFontSize,
                            height: HomeSizes.shopCardDetailLineHeight,
                            color: AppColors.sub,
                          ),
                        ),
                    ],
                  ),
                ),
                const AppIcon(
                  AppIconGlyph.chevronRight,
                  size: HomeSizes.shopCardChevronSize,
                  color: AppColors.sub,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (showsHours) return card;
    // 読み込み中・失敗の表示（「再試行」のボタン）は、押すとお店の画面に進むカードの
    // 中に入れず、カードの下に出す（ボタンの中にボタンを置かない）。
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card,
        KeyedSubtree(
          key: HomeKeys.hoursSection,
          child: AsyncSection(
            value: hours,
            onRetry: () => ref.invalidate(businessHoursProvider),
            data: (_) => const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }

  /// 「月・火・水・金・土　10:00〜20:00」の行と「定休日：木曜日」の行。
  /// 営業する曜日・定休日がないときは、その行を出さない。
  static String _hoursSummary(AppLocalizations l10n, WeeklyHours hours) {
    String weekdays(List<int> weekdays) => [
      for (final weekday in weekdays) l10n.weekdayNameOf(weekday),
    ].join(l10n.shopWeekdaySeparator);
    return [
      for (final group in hours.groups)
        l10n.shopHoursLine(
          weekdays(group.weekdays),
          l10n.businessHoursRange(
            formatTime(group.openTime),
            formatTime(group.closeTime),
          ),
        ),
      if (hours.closedWeekdays.isNotEmpty)
        l10n.homeShopClosedWeekdays(
          [
            for (final weekday in hours.closedWeekdays)
              l10n.shopClosedWeekday(l10n.weekdayNameOf(weekday)),
          ].join(l10n.shopWeekdaySeparator),
        ),
    ].join('\n');
  }
}
