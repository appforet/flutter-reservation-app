import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/shop_sizes.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_placeholder_box.dart';
import 'package:reservation_app/core/widgets/app_section_header.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/single_navigation.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/home/domain/last_reception.dart';
import 'package:reservation_app/features/home/domain/weekly_hours.dart';
import 'package:reservation_app/features/home/presentation/shop_view_model.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// お店の画面の Key（文言の変更で壊れないもの）。
abstract final class ShopKeys {
  /// 「電話する」。
  static const call = Key('shop.call');

  /// 「予約する」。
  static const reserve = Key('shop.reserve');

  /// 営業時間・定休日・臨時休業の部分。「再試行」は、この中の `AsyncSectionKeys.retry`。
  static const hoursSection = Key('shop.hoursSection');

  /// 営業時間の行の中身。
  static const hours = Key('shop.hours');

  /// 定休日の行の中身。
  static const closedWeekdays = Key('shop.closedWeekdays');

  /// 臨時休業（今日〜30 日後の休業日）の行の中身。
  static const temporaryClosures = Key('shop.temporaryClosures');

  /// 電話番号の行の中身。
  static const phoneNumber = Key('shop.phoneNumber');

  /// 住所の行の中身。
  static const address = Key('shop.address');

  /// アクセスの行の中身（仮の値）。
  static const access = Key('shop.access');

  /// 駐車場の行の中身（仮の値）。
  static const parking = Key('shop.parking');

  /// 地図の代わりの枠（仮の表示）。
  static const mapPlaceholder = Key('shop.mapPlaceholder');

  /// 院長紹介の欄（仮の表示）。
  static const director = Key('shop.director');

  /// 院内の様子の欄（仮の表示）。
  static const interior = Key('shop.interior');
}

/// お客さんのお店のタブ（`/shop`、#87 の表の「お店」）。
///
/// 営業時間・休業日は [ShopViewModel] から受け取り、
/// 読めないときはエラーと「再試行」を出す（#87 要件 25 の後半）。
/// 最終受付の注記は、公開中のメニュー（ホームと同じもの）の
/// いちばん短い所要時間から求め、メニューが読めるまでは出さない。予約枠の間隔
/// が 60 分のときと、予約の決まりが読めるまでも出さない
/// （[lastReceptionMinutesBeforeClose]、#132。求めるのは [ShopViewModel]）。
/// 「予約する」はメニュー選択（`/reserve`）に進む。
///
/// デザイン案: docs/2-basic-design/design/ShopInfo.dc.html
class ShopPage extends ConsumerStatefulWidget {
  const ShopPage({super.key});

  @override
  ConsumerState<ShopPage> createState() => _ShopPageState();
}

class _ShopPageState extends ConsumerState<ShopPage> with SingleNavigation {
  ShopViewModelProvider get _viewModel =>
      shopViewModelProvider(ShopAudience.customer);

  /// アプリが前面に戻ったことを知るためのもの。
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Android では、端末のスリープ中に Timer が進まない。前面に戻ったら、日付が
    // 変わっていれば、休業日の範囲を求め直させる（#229）。
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (mounted) ref.read(_viewModel.notifier).refreshIfDayChanged();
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
    // 開いたまま日付が変わったら、休業日の範囲（今日〜30 日後）を求め直すのは、
    // ViewModel（昨日の休業日を出し続けない）。
    final state = ref.watch(_viewModel);
    final viewModel = ref.read(_viewModel.notifier);
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppTopBar(title: l10n.shopPageTitle),
      body: ShopInfoView(
        hoursSection: KeyedSubtree(
          key: ShopKeys.hoursSection,
          child: AsyncSection(
            value: state.hours,
            onRetry: viewModel.retryHours,
            data: (data) => ShopHoursRows(
              hours: data.hours,
              lastReceptionMinutes: state.lastReceptionMinutes,
              temporaryClosures: [
                for (final date in data.closedDays)
                  l10n.monthDayWeekdayOf(date),
              ],
            ),
          ),
        ),
        onReserve: () => navigateOnce(() => context.go(AppRoutes.reserve)),
        onCall: (phoneNumber) => unawaited(viewModel.callPhone(phoneNumber)),
      ),
    );
  }
}

/// ログインしていない人のお店の画面（`/welcome/shop`、#87 要件 15・25）。
///
/// 本文は、お客さんのお店のタブ（[ShopPage]）と同じ [ShopInfoView] を使う。下のタブは
/// 出さず、上部のバーの戻るでようこそに戻る。「予約する」はログイン画面に進み、
/// 「電話する」はログインしていなくても使える。
///
/// 営業時間・休業日は、お客さんのお店のタブと同じ ViewModel（[ShopViewModel]）から
/// 受け取る。
/// 読めないとき（ルールをまだ本番に反映していない・通信できないなど）は、エラーと
/// 「再試行」の代わりに、ARB の固定の文言（初期データの営業時間・定休日の目安、
/// [ShopFallbackHoursRows]）を出す。一度読めたあとに失敗したときは、読めていた
/// 値（[ShopUiState.lastHours]）を出し続ける。
/// ログインしていない人はメニューを読めないので、最終受付の注記は出さない。
///
/// デザイン案: docs/2-basic-design/design/ShopInfo.dc.html
class WelcomeShopPage extends ConsumerStatefulWidget {
  const WelcomeShopPage({super.key});

  @override
  ConsumerState<WelcomeShopPage> createState() => _WelcomeShopPageState();
}

class _WelcomeShopPageState extends ConsumerState<WelcomeShopPage>
    with SingleNavigation {
  ShopViewModelProvider get _viewModel =>
      shopViewModelProvider(ShopAudience.signedOut);

  /// アプリが前面に戻ったことを知るためのもの。
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Android では、端末のスリープ中に Timer が進まない。前面に戻ったら、日付が
    // 変わっていれば、休業日の範囲を求め直させる（#229）。
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (mounted) ref.read(_viewModel.notifier).refreshIfDayChanged();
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
    // 開いたまま日付が変わったら、休業日の範囲を求め直すのは、ViewModel（お客さんの
    // お店のタブと同じ）。前の日の範囲の休業日は、出し続けない。
    final state = ref.watch(_viewModel);
    final hoursSection = switch ((state.hours, state.lastHours)) {
      (_, final value?) => ShopHoursRows(
        hours: value.hours,
        temporaryClosures: [
          for (final date in value.closedDays) l10n.monthDayWeekdayOf(date),
        ],
      ),
      // まだ一度も読めずに失敗したときは、エラーにせず固定の文言にする。
      (AsyncValue(hasError: true), _) => const ShopFallbackHoursRows(),
      _ => const LoadingSection(),
    };
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppTopBar(
        title: l10n.shopPageTitle,
        onBack: () =>
            context.canPop() ? context.pop() : context.go(AppRoutes.welcome),
      ),
      body: ShopInfoView(
        hoursSection: KeyedSubtree(
          key: ShopKeys.hoursSection,
          child: hoursSection,
        ),
        onReserve: () => navigateOnce(() => context.push(AppRoutes.login)),
        onCall: (phoneNumber) =>
            unawaited(ref.read(_viewModel.notifier).callPhone(phoneNumber)),
      ),
    );
  }
}

/// お店の画面の本文（店名・「電話する」「予約する」・営業時間などの欄・地図・院長紹介・院内の様子）。
///
/// 経路に依存しないので、ログインしていない人のお店の画面（`/welcome/shop`、#97）
/// からも使う。営業時間・定休日の行（[hoursSection]）と、「予約する」の行き先
/// （[onReserve]）、「電話する」の処理（[onCall]）は、使う画面が渡す。住所・アクセス・
/// 駐車場・電話番号の行と「電話する」のボタンは、ここで持つ。
///
/// アクセス・駐車場の値と、地図・院長紹介・院内の様子は、お店の情報を持つまでの仮の表示で、
/// デザイン案の置き場の文字（`[最寄り駅から徒歩◯分]` など）と枠をそのまま出す。
/// 中身は、お店情報の Spec（#87 の Follow-Ups 4）で足す。押しても何も起きない
/// 部品にはしない（ただの表示）。住所は、予約詳細と同じ架空の住所（`storeAddress`）。
/// デザイン案の写真・特徴の印・紹介文は、まだ出さない。
///
/// デザイン案: docs/2-basic-design/design/ShopInfo.dc.html
class ShopInfoView extends StatelessWidget {
  const ShopInfoView({
    required this.hoursSection,
    required this.onReserve,
    required this.onCall,
    super.key,
  });

  /// 営業時間・定休日の行（ふつうは [ShopHoursRows]。読み込み中・失敗の表示を含む）。
  final Widget hoursSection;

  /// 「予約する」を押したときの処理。
  final VoidCallback onReserve;

  /// 「電話する」を押したときの処理。店舗の電話番号（ARB の `storePhoneNumber`）を渡す。
  final ValueChanged<String> onCall;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final phoneNumber = l10n.storePhoneNumber;
    return SingleChildScrollView(
      // 下は、MediaQuery の下の余白（下のタブの中では 0）を足す。下のタブのない
      // 画面（`/welcome/shop`、#97）で、ホームインジケータの下に入らないように。
      // 下の余白は、ほかの画面より広い（[ShopSizes.pageBottomPadding]）。
      padding: AppSizes.pagePadding.copyWith(
        bottom:
            ShopSizes.pageBottomPadding + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: ShopSizes.sectionGap,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.storeName,
                  style: const TextStyle(
                    fontFamily: AppFonts.heading,
                    fontFamilyFallback: AppFonts.headingFallback,
                    fontSize: AppSizes.pageTitleFontSize,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              // 2 つのボタンは同じ高さにそろえる（文字を大きくして片方が折り返しても）。
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSizes.buttonGap,
                  children: [
                    Expanded(
                      child: AppOutlinedButton(
                        key: ShopKeys.call,
                        label: l10n.shopCallButton,
                        glyph: AppIconGlyph.phone,
                        onPressed: () => onCall(phoneNumber),
                      ),
                    ),
                    Expanded(
                      child: AppPrimaryButton(
                        key: ShopKeys.reserve,
                        label: l10n.shopReserveButton,
                        glyph: AppIconGlyph.calendar,
                        onPressed: onReserve,
                      ),
                    ),
                  ],
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  border: Border.all(color: AppColors.line),
                  borderRadius: BorderRadius.circular(AppSizes.cardRadius),
                ),
                child: Padding(
                  padding: AppSizes.infoCardPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      hoursSection,
                      const _InfoDivider(),
                      ShopInfoRow(
                        glyph: AppIconGlyph.mapPin,
                        label: l10n.shopAddressLabel,
                        value: Text(l10n.storeAddress, key: ShopKeys.address),
                      ),
                      const _InfoDivider(),
                      ShopInfoRow(
                        glyph: AppIconGlyph.train,
                        label: l10n.shopAccessLabel,
                        value: Text(
                          l10n.shopAccessPlaceholder,
                          key: ShopKeys.access,
                        ),
                      ),
                      const _InfoDivider(),
                      ShopInfoRow(
                        glyph: AppIconGlyph.car,
                        label: l10n.shopParkingLabel,
                        value: Text(
                          l10n.shopParkingPlaceholder,
                          key: ShopKeys.parking,
                        ),
                      ),
                      const _InfoDivider(),
                      ShopInfoRow(
                        glyph: AppIconGlyph.phone,
                        label: l10n.shopPhoneLabel,
                        value: Text(
                          phoneNumber,
                          key: ShopKeys.phoneNumber,
                          style: const TextStyle(
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _HeadedSection(
                title: l10n.shopMapHeading,
                child: AppPlaceholderBox(
                  key: ShopKeys.mapPlaceholder,
                  glyph: AppIconGlyph.mapPin,
                  label: l10n.shopMapPlaceholder,
                  iconSize: ShopSizes.placeholderIconSize,
                  fontSize: ShopSizes.mapPlaceholderFontSize,
                  height: ShopSizes.mapHeight,
                  borderRadius: BorderRadius.circular(AppSizes.cardRadius),
                ),
              ),
              _HeadedSection(
                title: l10n.shopDirectorHeading,
                child: const _DirectorCard(key: ShopKeys.director),
              ),
              _HeadedSection(
                title: l10n.shopInteriorHeading,
                child: const _InteriorTiles(key: ShopKeys.interior),
              ),
            ],
          ),
          // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
          const SnackBarInsetSpacer(),
        ],
      ),
    );
  }
}

/// お店の画面の営業時間・定休日・臨時休業の行。
///
/// 営業時間は、同じ時刻の曜日を 1 行にまとめ、最後に最終受付の注記
/// （[lastReceptionMinutes] があるとき）を付ける。
/// 臨時休業（[temporaryClosures]、今日〜30 日後の休業日の日付）は、ないときは行を出さない。
class ShopHoursRows extends StatelessWidget {
  const ShopHoursRows({
    required this.hours,
    this.lastReceptionMinutes,
    this.temporaryClosures = const [],
    super.key,
  });

  final WeeklyHours hours;

  /// 最終受付が営業時間の終了の何分前か（[lastReceptionMinutesBeforeClose]）。
  /// `null` なら注記を出さない（公開中のメニューがない・まだ読めていない）。
  final int? lastReceptionMinutes;

  /// 臨時休業の日付（「11月25日（水）」の形、早い順）。
  final List<String> temporaryClosures;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String weekdays(List<int> weekdays) => [
      for (final weekday in weekdays) l10n.weekdayNameOf(weekday),
    ].join(l10n.shopWeekdaySeparator);
    final hourLines = [
      for (final group in hours.groups)
        l10n.shopHoursLine(
          weekdays(group.weekdays),
          l10n.businessHoursRange(
            formatTime(group.openTime),
            formatTime(group.closeTime),
          ),
        ),
    ];
    return _HoursRows(
      hours: hourLines.isEmpty
          ? l10n.shopNone
          : [
              ...hourLines,
              if (lastReceptionMinutes case final minutes?)
                l10n.shopLastReceptionNote(minutes),
            ].join('\n'),
      closedWeekdays: hours.closedWeekdays.isEmpty
          ? l10n.shopNone
          : [
              for (final weekday in hours.closedWeekdays)
                l10n.shopClosedWeekday(l10n.weekdayNameOf(weekday)),
            ].join(l10n.shopWeekdaySeparator),
      temporaryClosures: temporaryClosures,
    );
  }
}

/// 営業時間を読めないときの、営業時間・定休日の行（ARB の固定の文言。#87 要件 25）。
///
/// 文言は初期データの営業時間・定休日の目安で、読めたときの [ShopHoursRows] と同じ形に
/// する。臨時休業と最終受付の注記は出さない。ログインしていない人のお店の画面
/// （[WelcomeShopPage]）だけが使う。
class ShopFallbackHoursRows extends StatelessWidget {
  const ShopFallbackHoursRows({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _HoursRows(
      hours: l10n.shopFallbackHours,
      closedWeekdays: l10n.shopFallbackClosedWeekdays,
    );
  }
}

/// 営業時間・定休日・臨時休業の行の並び。臨時休業がないときは、その行を出さない。
class _HoursRows extends StatelessWidget {
  const _HoursRows({
    required this.hours,
    required this.closedWeekdays,
    this.temporaryClosures = const [],
  });

  final String hours;
  final String closedWeekdays;
  final List<String> temporaryClosures;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShopInfoRow(
          glyph: AppIconGlyph.clock,
          label: l10n.shopHoursLabel,
          value: Text(hours, key: ShopKeys.hours),
        ),
        const _InfoDivider(),
        ShopInfoRow(
          glyph: AppIconGlyph.calendar,
          label: l10n.shopClosedWeekdaysLabel,
          value: Text(closedWeekdays, key: ShopKeys.closedWeekdays),
        ),
        if (temporaryClosures.isNotEmpty) ...[
          const _InfoDivider(),
          ShopInfoRow(
            glyph: AppIconGlyph.calendar,
            label: l10n.shopTemporaryClosuresLabel,
            value: Text(
              temporaryClosures.join('\n'),
              key: ShopKeys.temporaryClosures,
            ),
          ),
        ],
      ],
    );
  }
}

/// お店の画面の欄の 1 行（左にアイコン、右に名前と中身）。
///
/// デザイン案: docs/2-basic-design/design/ShopInfo.dc.html の `section` の中の行
/// （`padding:12px 0;gap:12px`、名前は 12px sub、中身は 15px ink・行の高さ 1.6）
class ShopInfoRow extends StatelessWidget {
  const ShopInfoRow({
    required this.glyph,
    required this.label,
    required this.value,
    super.key,
  });

  final AppIconGlyph glyph;
  final String label;

  /// 中身（[Text] など。文字の様式は、この行が決める）。
  final Widget value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: AppSizes.infoRowPadding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSizes.infoRowGap,
        children: [
          AppIcon(glyph, size: AppSizes.infoIconSize, color: AppColors.pd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSizes.infoLabelGap,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: AppSizes.infoLabelFontSize,
                    color: AppColors.sub,
                  ),
                ),
                DefaultTextStyle.merge(
                  style: const TextStyle(
                    fontSize: AppSizes.infoValueFontSize,
                    height: AppSizes.infoValueLineHeight,
                    color: AppColors.ink,
                  ),
                  child: value,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// 見出しの付いた欄（「地図」「院長紹介」「院内の様子」）。
///
/// デザイン案: docs/2-basic-design/design/ShopInfo.dc.html の `section`（`gap:12px`、見出しは h2 18px）
class _HeadedSection extends StatelessWidget {
  const _HeadedSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: ShopSizes.headedSectionGap,
    children: [
      AppSectionHeader(title: title),
      child,
    ],
  );
}

/// 院長紹介のカード（仮の表示）。左に写真の丸い枠、右に「院長」・名前・紹介文。
///
/// デザイン案: docs/2-basic-design/design/ShopInfo.dc.html の院長紹介（`padding:16px;gap:14px`、
/// 写真 84×84 の丸、「院長」12px sub、名前 17px 太字、紹介文 13px・行の高さ 1.75）
class _DirectorCard extends StatelessWidget {
  const _DirectorCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(AppSizes.cardRadius),
      ),
      child: Padding(
        padding: ShopSizes.directorCardPadding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: ShopSizes.directorCardGap,
          children: [
            AppPlaceholderBox(
              glyph: AppIconGlyph.person,
              label: l10n.shopDirectorPhotoPlaceholder,
              iconSize: ShopSizes.placeholderIconSize,
              fontSize: ShopSizes.directorPhotoFontSize,
              width: ShopSizes.directorPhotoSize,
              height: ShopSizes.directorPhotoSize,
              borderRadius: BorderRadius.circular(
                ShopSizes.directorPhotoSize / 2,
              ),
            ),
            // 「院長」・名前・紹介文は、読み上げで 1 つにまとめて読む（写真の枠は読まない）。
            Expanded(
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: ShopSizes.directorTextGap,
                  children: [
                    Text(
                      l10n.shopDirectorRole,
                      style: const TextStyle(
                        fontSize: ShopSizes.directorRoleFontSize,
                        color: AppColors.sub,
                      ),
                    ),
                    Text(
                      l10n.shopDirectorNamePlaceholder,
                      style: const TextStyle(
                        fontFamily: AppFonts.heading,
                        fontFamilyFallback: AppFonts.headingFallback,
                        fontSize: ShopSizes.directorNameFontSize,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      l10n.shopDirectorProfilePlaceholder,
                      style: const TextStyle(
                        fontSize: ShopSizes.directorProfileFontSize,
                        height: ShopSizes.directorProfileLineHeight,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 院内の様子（仮の表示）。写真の代わりの枠を 3 つ、同じ幅で横に並べる。
///
/// デザイン案: docs/2-basic-design/design/ShopInfo.dc.html の院内の様子
/// （`grid-template-columns:repeat(3, minmax(0, 1fr));gap:8px`、
/// 枠は高さ 104・角丸 12・文字 12px）
class _InteriorTiles extends StatelessWidget {
  const _InteriorTiles({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      spacing: ShopSizes.interiorGap,
      children: [
        for (final label in [
          l10n.shopInteriorTreatmentRoom,
          l10n.shopInteriorWaitingArea,
          l10n.shopInteriorExterior,
        ])
          Expanded(
            child: AppPlaceholderBox(
              glyph: AppIconGlyph.image,
              label: label,
              iconSize: ShopSizes.placeholderIconSize,
              fontSize: ShopSizes.interiorTileFontSize,
              height: ShopSizes.interiorTileHeight,
              borderRadius: BorderRadius.circular(ShopSizes.interiorTileRadius),
            ),
          ),
      ],
    );
  }
}

/// 欄の行の間の線（`height:1px;background:line`）。
class _InfoDivider extends StatelessWidget {
  const _InfoDivider();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: ShopSizes.infoGap),
    child: Divider(
      height: AppSizes.dividerThickness,
      thickness: AppSizes.dividerThickness,
      color: AppColors.line,
    ),
  );
}
