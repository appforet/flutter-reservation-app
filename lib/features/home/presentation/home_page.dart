import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/day_change_timer.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/url/phone_call.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/single_navigation.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/home/presentation/home_format.dart';
import 'package:reservation_app/features/home/presentation/home_providers.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/presentation/menu_card.dart';
import 'package:reservation_app/features/reservation/presentation/availability_providers.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// ホームの Key（文言の変更で壊れないもの）。
abstract final class HomeKeys {
  /// 浮いた「予約する」ボタン。
  static const reserveButton = Key('home.reserveButton');

  /// メニューのカード。
  static Key menuCard(String menuId) => ValueKey('home.menuCard:$menuId');

  /// 電話番号のリンク。
  static const phoneLink = Key('home.phoneLink');

  /// 店舗の紹介（写真・店舗名・ひとことの紹介・紹介文）の部分。
  static const intro = Key('home.intro');

  /// メニューの部分。「再試行」は、この中の `AsyncSectionKeys.retry`。
  static const menuSection = Key('home.menuSection');

  /// 公開中のメニューがないときの「現在予約できるメニューはありません」。
  static const noMenus = Key('home.noMenus');

  /// 営業時間の部分。「再試行」は、この中の `AsyncSectionKeys.retry`。
  static const hoursSection = Key('home.hoursSection');

  /// 曜日（`DateTime.monday`〜`DateTime.sunday`）の営業時間の行。
  static Key hoursRow(int weekday) => ValueKey('home.hoursRow:$weekday');

  /// 休業日の行の並び。
  static const closedDays = Key('home.closedDays');

  /// アクセスの部分。
  static const access = Key('home.access');
}

/// お客さんのホーム（`/home`、#33 要件 10〜17）。
///
/// 上から、店舗の紹介・メニュー・営業時間・アクセスを並べ、右下に浮いた
/// 「予約する」ボタンを置く。メニューと営業時間だけを Firestore から読み、
/// ほかは ARB と同梱の画像で持つ。
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  /// 見出しの写真（出どころは `assets/images/README.md`）。
  static const storePhotoAsset = 'assets/images/home/store.webp';

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage>
    with SingleNavigation, DayChangeTimer {
  /// 「予約する」タブのメニュー選択に進む（#33 要件 4）。下部タブの「予約する」と
  /// 同じく、予約の流れはメニュー選択からやり直す（要件 29）。
  void _startReservation() => navigateOnce(() {
    ref.invalidate(reservationFlowProvider);
    context.go(AppRoutes.reserve);
  });

  /// [menu] を選んだ状態で、「予約する」タブの日時選択を開く（#33 要件 11）。
  ///
  /// 日時選択はメニュー選択の下の経路なので、`go` で開くと画面の積み重ねが
  /// 「メニュー選択 → 日時選択」になり、「戻る」でメニュー選択に戻る
  /// （#33 技術的な決定 13）。
  void _openMenu(Menu menu) => navigateOnce(() {
    ref.invalidate(reservationFlowProvider);
    ref.read(reservationFlowProvider.notifier).selectMenu(menu);
    context.go(AppRoutes.reserveDatetime);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // 開いたまま日付が変わったら、休業日の範囲（今日〜30 日後）を求め直す
    // （#33 要件 10。昨日の休業日を出し続けない）。
    callOnDayChange(
      today: ref.watch(homeClosedDaysRangeProvider).from,
      now: ref.read(clockProvider).now(),
      onDayChange: () => ref.invalidate(homeClosedDaysRangeProvider),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.homeTitle),
        actions: const [AccountMenuButton()],
      ),
      body: SingleChildScrollView(
        // 最後の行（電話番号）も、浮いた「予約する」ボタンに隠れずに見られるよう、
        // ボタンの高さ（56）と余白のぶんを下に空ける（#33 要件 50）。浮いた
        // タブバーのぶんは、外枠が渡す下の余白を足す（ボタンはその上に置かれる）。
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          104 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
          // spacing の間隔を空けないよう、余白は外側の Column に置く。
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 28,
              children: [
                const _Intro(),
                _MenuSection(onOpen: _openMenu),
                const _HoursSection(),
                const _AccessSection(),
              ],
            ),
            const SnackBarInsetSpacer(),
          ],
        ),
      ),
      // 外枠の下部タブの上（このページの Scaffold の本文の右下）に置くので、
      // タブバーとは重ならない。
      floatingActionButton: FloatingActionButton.extended(
        key: HomeKeys.reserveButton,
        onPressed: _startReservation,
        icon: const Icon(Icons.edit_calendar_outlined),
        label: Text(
          l10n.reserveTitle,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// 部分の見出し（「メニュー」「営業時間」「アクセス」）。
class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
    ),
  );
}

/// 見出しの写真・店舗名・ひとことの紹介・紹介文。読み込みを待たずに出す。
class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return Column(
      key: HomeKeys.intro,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Semantics(
          image: true,
          label: l10n.storePhotoLabel,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: AspectRatio(
              aspectRatio: 358 / 196,
              child: Image.asset(
                HomePage.storePhotoAsset,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (context, error, stackTrace) =>
                    ColoredBox(color: colors.surfaceContainer),
              ),
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.storeName,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            Text(
              l10n.storeCatchphrase,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: colors.primary,
              ),
            ),
          ],
        ),
        Text(
          l10n.storeIntroduction,
          style: TextStyle(
            fontSize: 15,
            height: 1.8,
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// メニュー（公開中のもの、メニュー選択と同じ順）のカード（#33 要件 10・16）。
class _MenuSection extends ConsumerWidget {
  const _MenuSection({required this.onOpen});

  final ValueChanged<Menu> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        _SectionHeading(l10n.homeMenuHeading),
        KeyedSubtree(
          key: HomeKeys.menuSection,
          child: AsyncSection(
            value: ref.watch(publishedMenusProvider),
            onRetry: () => ref.invalidate(publishedMenusProvider),
            data: (menus) => menus.isEmpty
                ? Padding(
                    key: HomeKeys.noMenus,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      l10n.noMenusAvailable,
                      textAlign: TextAlign.center,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      for (final menu in menus)
                        MenuCard(
                          key: HomeKeys.menuCard(menu.id),
                          menu: menu,
                          imageWidth: 96,
                          onTap: () => onOpen(menu),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

/// 曜日ごとの営業時間の表と、今日から 30 日後までの休業日の行（#33 要件 10）。
class _HoursSection extends ConsumerWidget {
  const _HoursSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        _SectionHeading(l10n.homeHoursHeading),
        KeyedSubtree(
          key: HomeKeys.hoursSection,
          child: AsyncSection(
            value: ref.watch(homeHoursProvider),
            onRetry: () => retryHomeHours(ref),
            data: (data) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                _HoursTable(hours: data.hours),
                // 該当する休業日がないときは、この行を出さない。
                if (data.closedDays.isNotEmpty)
                  Semantics(
                    key: HomeKeys.closedDays,
                    container: true,
                    label: l10n.upcomingClosedDaysLabel,
                    explicitChildNodes: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        for (final date in data.closedDays)
                          _ClosedDayRow(text: l10n.closedDayNoticeOf(date)),
                      ],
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

class _HoursTable extends StatelessWidget {
  const _HoursTable({required this.hours});

  final BusinessHours hours;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.slotTableHeader,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          children: [
            for (
              var weekday = DateTime.monday;
              weekday <= DateTime.sunday;
              weekday++
            )
              _HoursRow(
                key: HomeKeys.hoursRow(weekday),
                day: l10n.weekdayNameOf(weekday),
                dayColor: switch (weekday) {
                  DateTime.saturday => AppTheme.saturdayText,
                  DateTime.sunday => AppTheme.sundayText,
                  _ => colors.onSurface,
                },
                openHours: hours.onWeekday(weekday),
                showDivider: weekday != DateTime.sunday,
              ),
          ],
        ),
      ),
    );
  }
}

class _HoursRow extends StatelessWidget {
  const _HoursRow({
    required this.day,
    required this.dayColor,
    required this.openHours,
    required this.showDivider,
    super.key,
  });

  final String day;
  final Color dayColor;

  /// その曜日の営業時間。営業しない曜日（定休日）は `null`。
  final DayHours? openHours;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final openHours = this.openHours;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: showDivider
            ? const Border(bottom: BorderSide(color: AppTheme.slotTableBorder))
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: MergeSemantics(
          child: Row(
            children: [
              SizedBox(
                width: 48,
                child: Text(
                  day,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: dayColor,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  openHours == null
                      ? l10n.regularHoliday
                      : l10n.businessHoursRange(
                          formatTime(openHours.openTime),
                          formatTime(openHours.closeTime),
                        ),
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 15,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: openHours == null ? colors.error : colors.onSurface,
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

/// 「11月25日（水）はお休みです」の 1 行。
class _ClosedDayRow extends StatelessWidget {
  const _ClosedDayRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppTheme.closedDayNotice,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        spacing: 8,
        children: [
          const Icon(
            Icons.event_busy_outlined,
            size: 18,
            color: AppTheme.onClosedDayNotice,
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                color: AppTheme.onClosedDayNotice,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// 住所・最寄り駅からの道のり・電話番号（#33 要件 10・12）。地図は載せない。
class _AccessSection extends ConsumerWidget {
  const _AccessSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final phoneNumber = l10n.storePhoneNumber;
    return Column(
      key: HomeKeys.access,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        _SectionHeading(l10n.homeAccessHeading),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppTheme.slotTableHeader,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _AccessRow(
                  icon: Icons.place_outlined,
                  label: l10n.addressLabel,
                  child: Text('${l10n.storePostalCode}\n${l10n.storeAddress}'),
                ),
                _AccessRow(
                  icon: Icons.train_outlined,
                  label: l10n.directionsLabel,
                  child: Text(l10n.storeDirections),
                ),
                _AccessRow(
                  icon: Icons.phone_outlined,
                  label: l10n.phoneNumberLabel,
                  showDivider: false,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      link: true,
                      child: InkWell(
                        key: HomeKeys.phoneLink,
                        onTap: () => unawaited(callPhone(ref, phoneNumber)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            phoneNumber,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: colors.primary,
                              decoration: TextDecoration.underline,
                              decorationColor: colors.primary,
                            ),
                          ),
                        ),
                      ),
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

class _AccessRow extends StatelessWidget {
  const _AccessRow({
    required this.icon,
    required this.label,
    required this.child,
    this.showDivider = true,
  });

  final IconData icon;

  /// 印の読み上げ用の名前（「住所」など）。
  final String label;
  final Widget child;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: showDivider
            ? const Border(bottom: BorderSide(color: AppTheme.slotTableBorder))
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Icon(icon, size: 20, color: colors.primary, semanticLabel: label),
            Expanded(
              child: DefaultTextStyle.merge(
                style: const TextStyle(fontSize: 15, height: 1.6),
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
