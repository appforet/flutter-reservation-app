import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/refresh_timer.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/my_page_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_card.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_section_header.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/single_navigation.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';
import 'package:reservation_app/features/profile/application/signed_in_customer_profile_provider.dart';
import 'package:reservation_app/features/profile/data/profile_repository.dart';
import 'package:reservation_app/features/profile/domain/member_number.dart';
import 'package:reservation_app/features/reservation/application/signed_in_customer_reservations_provider.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/customer_reservation_list.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/reservation/domain/visit_count.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_display_status_badge.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// マイページの Key（文言の変更で壊れないもの）。
///
/// 前の予約一覧（`/reservations`）から役割が残る部品は、前の Key の値のままにする
/// （技術的な決定 4）。
abstract final class MyPageKeys {
  static const name = Key('mypage.name');
  static const avatarIcon = Key('mypage.avatarIcon');

  /// お名前の下の、会員番号と来店の回数の行。
  static const memberLine = Key('mypage.memberLine');
  static const list = Key('customerReservations.list');
  static const upcomingHeading = Key('customerReservations.upcomingHeading');
  static const pastHeading = Key('customerReservations.pastHeading');
  static const empty = Key('customerReservations.empty');
  static const reserveButton = Key('customerReservations.reserve');
  static const logout = Key('mypage.logout');

  /// 「プロフィール編集」の行（#134 要件 35）。
  static const profileEdit = Key('mypage.profileEdit');

  /// [reservationId] の予約の行（押すと予約詳細を開く）。
  static Key row(String reservationId) =>
      ValueKey('customerReservations.row:$reservationId');

  /// [reservationId] の予約の状態の印（予約履歴の行）。
  static Key status(String reservationId) =>
      ValueKey('customerReservations.status:$reservationId');
}

/// マイページ（`/mypage`、要件 14・16・21・22、ユーザーストーリー 4）。
///
/// お名前と会員番号・来店の回数、「ご予約中」（これからの予約。日時の近い順）、「予約履歴」（来店済みと
/// キャンセル済み。新しい順）、ログアウトを並べる。予約の行を押すと予約詳細を開く。
/// キャンセルは予約詳細で行う。
///
/// デザイン案: docs/2-basic-design/design/MyPage.dc.html
class MyPage extends ConsumerStatefulWidget {
  const MyPage({super.key});

  @override
  ConsumerState<MyPage> createState() => _MyPageState();
}

class _MyPageState extends ConsumerState<MyPage>
    with SingleNavigation, RefreshTimer {
  /// ログアウトの確認やログアウトを待っている間か（続けて押されても 1 回だけにする）。
  bool _logoutInProgress = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final reservationsValue = ref.watch(signedInCustomerReservationsProvider);
    // 描き直しのたびに今の時刻で求め直すので、開いたまま予約の時刻を過ぎると、
    // 予約履歴の「来店済み」と同じ時に回数が増える（#134 要件 33）。
    final now = ref.read(clockProvider).now();
    return Scaffold(
      appBar: AppTopBar(title: l10n.mypageTitle),
      body: ListView(
        key: MyPageKeys.list,
        // 下は、MediaQuery の下の余白（下のタブの中では 0）を足す。
        padding: AppSizes.pagePadding.copyWith(
          bottom:
              AppSizes.pagePadding.bottom +
              MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _ProfileCard(
            // 予約が読めない間（読み込み中・失敗）は、回数を出さない（#134 要件 34）。
            visitCount: AsyncSection.showsData(reservationsValue)
                ? visitCountOf(reservationsValue.requireValue, now: now)
                : null,
          ),
          const SizedBox(height: MyPageSizes.sectionGap),
          AsyncSection(
            value: reservationsValue,
            onRetry: () => ref.invalidate(customerReservationsProvider),
            data: (reservations) {
              final list = CustomerReservationList.split(
                reservations,
                now: now,
              );
              // 開いたまま、いちばん近いご予約の開始時刻を過ぎたら、予約履歴に移して
              // 「来店済み」にする（要件 21。開始時刻ちょうどは来店済み）。
              scheduleRefresh(now: now, deadline: list.nextStartAt);
              return _Reservations(
                list: list,
                now: now,
                onOpen: _openDetail,
                onReserve: _startReservation,
              );
            },
          ),
          const SizedBox(height: MyPageSizes.sectionGap),
          _ProfileEditRow(onTap: _openProfileEdit),
          const SizedBox(height: MyPageSizes.sectionGap),
          _LogoutRow(onTap: _logout),
          // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
          const SnackBarInsetSpacer(),
        ],
      ),
    );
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

  void _openProfileEdit() =>
      navigateOnce(() => context.go(AppRoutes.mypageProfile));

  void _openDetail(Reservation reservation) => navigateOnce(
    () => context.go(AppRoutes.reservationDetail(reservation.id)),
  );

  /// 「予約する」タブのメニュー選択に、最初から進む（#33 要件 5、要件 29）。
  void _startReservation() => navigateOnce(() {
    ref.invalidate(reservationFlowProvider);
    context.go(AppRoutes.reserve);
  });
}

/// お名前のカード。お名前は、プロフィールの姓と名から作る（#134 要件 4）。
/// お名前の下に、会員番号と来店の回数（[visitCount]）を 1 行で出す（#134 要件 7・33）。
/// [visitCount] が `null`（予約が読めない）ときは、会員番号だけを出す（#134 要件 34）。
///
/// プロフィールの読み込み中・読めないとき（作ったあとにドキュメントがなくなったときを
/// 含む）は、ほかの部分と同じ進行表示・失敗の表示と「再試行」を出す（#134 要件 31）。
class _ProfileCard extends ConsumerWidget {
  const _ProfileCard({required this.visitCount});

  final int? visitCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncSection(
      value: ref.watch(signedInCustomerProfileProvider),
      onRetry: () => ref.invalidate(customerProfileProvider),
      data: (profile) => _ProfileCardContent(
        name: profile.fullName,
        memberNumber: formatMemberNumber(profile.memberNumber),
        visitCount: visitCount,
      ),
    );
  }
}

class _ProfileCardContent extends StatelessWidget {
  const _ProfileCardContent({
    required this.name,
    required this.memberNumber,
    required this.visitCount,
  });

  final String name;

  /// 0 で埋めた会員番号（例: `000123`）。
  final String memberNumber;

  final int? visitCount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      padding: MyPageSizes.profilePadding,
      child: Row(
        spacing: MyPageSizes.profileGap,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.soft,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: MyPageSizes.avatarSize,
              child: Center(
                child: AppIcon(
                  AppIconGlyph.person,
                  key: MyPageKeys.avatarIcon,
                  size: MyPageSizes.avatarIconSize,
                  color: AppColors.pd,
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: MyPageSizes.profileLineGap,
              children: [
                Text(
                  name.isEmpty
                      ? l10n.mypageCustomerNameUnknown
                      : l10n.mypageCustomerName(name),
                  key: MyPageKeys.name,
                  style: const TextStyle(
                    fontFamily: AppFonts.heading,
                    fontFamilyFallback: AppFonts.headingFallback,
                    fontSize: MyPageSizes.profileNameFontSize,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                Text(
                  switch (visitCount) {
                    final count? => l10n.mypageMemberNumberAndVisitCount(
                      memberNumber,
                      count,
                    ),
                    null => l10n.mypageMemberNumber(memberNumber),
                  },
                  key: MyPageKeys.memberLine,
                  style: const TextStyle(
                    fontSize: MyPageSizes.profileMetaFontSize,
                    color: AppColors.sub,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 「ご予約中」と「予約履歴」。予約履歴がないときは、見出しごと出さない。
class _Reservations extends StatelessWidget {
  const _Reservations({
    required this.list,
    required this.now,
    required this.onOpen,
    required this.onReserve,
  });

  final CustomerReservationList list;
  final DateTime now;
  final ValueChanged<Reservation> onOpen;
  final VoidCallback onReserve;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: MyPageSizes.sectionGap,
      children: [
        _Section(
          header: AppSectionHeader(
            key: MyPageKeys.upcomingHeading,
            title: l10n.mypageUpcomingHeading,
          ),
          children: [
            if (list.upcoming.isEmpty)
              _NoUpcoming(onReserve: onReserve)
            else
              for (final reservation in list.upcoming)
                _UpcomingCard(
                  key: MyPageKeys.row(reservation.id),
                  reservation: reservation,
                  onTap: () => onOpen(reservation),
                ),
          ],
        ),
        if (list.past.isNotEmpty)
          _Section(
            header: AppSectionHeader(
              key: MyPageKeys.pastHeading,
              title: l10n.mypageHistoryHeading,
            ),
            children: [
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (index, reservation) in list.past.indexed) ...[
                      if (index > 0)
                        const Divider(
                          height: AppSizes.dividerThickness,
                          thickness: AppSizes.dividerThickness,
                          indent: MyPageSizes.rowDividerIndent,
                          color: AppColors.line,
                        ),
                      _HistoryRow(
                        key: MyPageKeys.row(reservation.id),
                        reservation: reservation,
                        status: reservationDisplayStatusOf(
                          reservation,
                          now: now,
                        ),
                        onTap: () => onOpen(reservation),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// 見出しと、その下に間隔をあけて並べる中身。
class _Section extends StatelessWidget {
  const _Section({required this.header, required this.children});

  final Widget header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: MyPageSizes.sectionContentGap,
    children: [header, ...children],
  );
}

/// これからの予約が 1 件もないときの案内と「予約する」（要件 33）。
class _NoUpcoming extends StatelessWidget {
  const _NoUpcoming({required this.onReserve});

  final VoidCallback onReserve;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      key: MyPageKeys.empty,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MyPageSizes.sectionContentGap,
        children: [
          Text(
            l10n.mypageNoUpcomingReservations,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: MyPageSizes.historyMenuFontSize,
              color: AppColors.sub,
            ),
          ),
          AppPrimaryButton(
            key: MyPageKeys.reserveButton,
            label: l10n.reserveTitle,
            onPressed: onReserve,
          ),
        ],
      ),
    );
  }
}

/// 「ご予約中」のカード。左に日付の札、真ん中に時刻とメニュー、右に矢印。
class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard({
    required this.reservation,
    required this.onTap,
    super.key,
  });

  final Reservation reservation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final date = JstDate.fromInstant(reservation.startAt);
    return Semantics(
      button: true,
      child: AppCard(
        tone: AppCardTone.soft,
        onTap: onTap,
        child: Row(
          spacing: MyPageSizes.upcomingGap,
          children: [
            _DateTile(date: date),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: MyPageSizes.upcomingLineGap,
                children: [
                  Text(
                    l10n.timeRangeOf(
                      reservation.startAt,
                      reservation.durationMinutes,
                    ),
                    style: const TextStyle(
                      fontSize: MyPageSizes.upcomingTimeFontSize,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    l10n.reservationMenuWithDuration(
                      reservation.menuName,
                      reservation.durationMinutes,
                    ),
                    style: const TextStyle(
                      fontSize: MyPageSizes.upcomingMenuFontSize,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
            const AppIcon(
              AppIconGlyph.chevronRight,
              size: MyPageSizes.upcomingChevronSize,
              color: AppColors.pd,
            ),
          ],
        ),
      ),
    );
  }
}

/// 「ご予約中」のカードの日付の札（月・日・曜日）。
class _DateTile extends StatelessWidget {
  const _DateTile({required this.date});

  final JstDate date;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const caption = TextStyle(
      fontSize: MyPageSizes.dateTileCaptionFontSize,
      color: AppColors.sub,
    );
    return Container(
      width: MyPageSizes.dateTileWidth,
      constraints: const BoxConstraints(
        minHeight: MyPageSizes.dateTileHeight,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.all(
          Radius.circular(MyPageSizes.dateTileRadius),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(l10n.mypageMonth(date.month), style: caption),
          Text(
            '${date.day}',
            style: const TextStyle(
              fontSize: MyPageSizes.dateTileDayFontSize,
              fontWeight: FontWeight.w700,
              height: MyPageSizes.dateTileDayHeight,
              color: AppColors.pd,
            ),
          ),
          Text(l10n.weekdayOf(date), style: caption),
        ],
      ),
    );
  }
}

/// 予約履歴の 1 行。日時・メニューと、状態の印（来店済み・キャンセル）。
class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.reservation,
    required this.status,
    required this.onTap,
    super.key,
  });

  final Reservation reservation;
  final ReservationDisplayStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final date = JstDate.fromInstant(reservation.startAt);
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: MyPageSizes.historyRowPadding,
          child: Row(
            spacing: MyPageSizes.historyRowGap,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: MyPageSizes.historyLineGap,
                  children: [
                    Text(
                      l10n.mypageHistoryWhen(
                        date.year,
                        twoDigits(date.month),
                        twoDigits(date.day),
                        l10n.weekdayOf(date),
                        formatTime(JstTime.fromInstant(reservation.startAt)),
                      ),
                      style: const TextStyle(
                        fontSize: MyPageSizes.historyWhenFontSize,
                        color: AppColors.sub,
                      ),
                    ),
                    Text(
                      l10n.reservationHistoryMenu(
                        reservation.menuName,
                        reservation.durationMinutes,
                      ),
                      style: const TextStyle(
                        fontSize: MyPageSizes.historyMenuFontSize,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              // 印は短い（「来店済み」「キャンセル」）ので、先に幅を取らせ、
              // 残りを日時とメニューに渡す。
              ReservationDisplayStatusBadge(
                key: MyPageKeys.status(reservation.id),
                status: status,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 「プロフィール編集」の行（#134 要件 35）。人のアイコン（pd）、文字、右の矢印。
///
/// デザイン案の同じカードの「お知らせ」「設定」「よくある質問」「お問い合わせ」の行は、
/// 押しても何も起きない部品を残さないよう、作る Spec まで出さない（#134 要件 2）。
class _ProfileEditRow extends StatelessWidget {
  const _ProfileEditRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Semantics(
        button: true,
        child: InkWell(
          key: MyPageKeys.profileEdit,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: MyPageSizes.actionRowHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MyPageSizes.actionRowHorizontalPadding,
              ),
              child: Row(
                spacing: MyPageSizes.actionRowGap,
                children: [
                  const AppIcon(
                    AppIconGlyph.person,
                    size: MyPageSizes.actionRowIconSize,
                    color: AppColors.pd,
                  ),
                  Expanded(
                    child: Text(
                      l10n.profileEditTitle,
                      style: const TextStyle(
                        fontSize: MyPageSizes.actionRowFontSize,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const AppIcon(
                    AppIconGlyph.chevronRight,
                    size: MyPageSizes.actionRowChevronSize,
                    color: AppColors.sub,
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

/// ログアウトの行（要件 14。お客さんのログアウトはマイページだけに置く）。
class _LogoutRow extends StatelessWidget {
  const _LogoutRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Semantics(
        button: true,
        child: InkWell(
          key: MyPageKeys.logout,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: MyPageSizes.actionRowHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MyPageSizes.actionRowHorizontalPadding,
              ),
              child: Row(
                spacing: MyPageSizes.actionRowGap,
                children: [
                  const AppIcon(
                    AppIconGlyph.logout,
                    size: MyPageSizes.actionRowIconSize,
                    color: AppColors.accent,
                  ),
                  Expanded(
                    child: Text(
                      l10n.logout,
                      style: const TextStyle(
                        fontSize: MyPageSizes.actionRowFontSize,
                        color: AppColors.accent,
                      ),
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
