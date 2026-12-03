import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_reservation_steps.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/single_navigation.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/presentation/booking_action_bar.dart';
import 'package:reservation_app/features/reservation/presentation/menu_option_card.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// メニュー選択の Key（文言の変更で壊れないもの）。
abstract final class MenuSelectionKeys {
  static Key card(String menuId) => ValueKey('menuCard:$menuId');
  static const empty = Key('menuSelection.empty');

  /// 「日時を選ぶ」。
  static const next = Key('menuSelection.next');

  /// 下の欄の、選んでいるメニューの表示。
  static const selected = Key('menuSelection.selected');
}

/// 予約の流れの 1: メニュー選択（`/reserve`、要件 25-1、#33 要件 25）。
///
/// メニューのカードを押すと、そのメニューを選ぶ（下の欄の「選択中」に出る）。
/// 「日時を選ぶ」で、選んだメニューの日時選択に進む。日時選択から戻ったときは、
/// 選んでいたメニューを選んだままにする。
///
/// ほかの画面から `/reserve` に入ってきたとき（この画面がいちばん上で作られたとき）は、
/// 予約の流れを最初からやり直す（要件 29）。日時選択などの下に作られたとき
/// （Web の戻る・進むで `/reserve/datetime` などを開き直したとき）は、選んだ内容を残す。
///
/// [menuId] を受け取ったとき（`/reserve?menuId=<ID>`、ホームのメニューのカードから）は、
/// 公開中のメニューを読み込んでから、その ID のメニューを選んで日時選択に置き換えて進む。
/// 見つからない・非公開のときは、メニュー選択のまま止まる（要件 66、技術的な決定 25）。
///
/// デザイン案: docs/2-basic-design/design/BookMenu.dc.html
class MenuSelectionPage extends ConsumerStatefulWidget {
  const MenuSelectionPage({this.menuId, super.key});

  /// 選んで日時選択に進むメニューの ID。`null` なら、メニュー選択を出す。
  final String? menuId;

  @override
  ConsumerState<MenuSelectionPage> createState() => _MenuSelectionPageState();
}

class _MenuSelectionPageState extends ConsumerState<MenuSelectionPage> {
  /// まだ選んでいない、[MenuSelectionPage.menuId] のメニュー。公開中のメニューが
  /// 読み込めたら、見つかっても見つからなくても 1 回で外す（日時選択から戻ったときや、
  /// メニューが更新されたときに、また進まない）。
  String? _pendingMenuId;

  /// 予約の流れを最初からやり直したか。やり直す前は、メニューを選ばない。
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _pendingMenuId = widget.menuId;
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void didUpdateWidget(MenuSelectionPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 経路の Key は問い合わせの部分を含まないので、`?menuId=` が変わっても
    // この画面は作り直されない。新しい URL の menuId に合わせる（「予約する」タブで
    // `?menuId=` の付かない `/reserve` に移ったときは、前の menuId で進まない）。
    if (widget.menuId == oldWidget.menuId) return;
    _pendingMenuId = widget.menuId;
    if (_pendingMenuId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingMenu());
    }
  }

  /// 作られた次の描画のあとに、予約の流れを始める。
  ///
  /// やり直しは描画のあとなので、`/reserve` に移るときの redirect と最初の描画は、
  /// やり直す前の予約の流れの状態を見る。`/reserve` の振り分けや表示に予約の流れの
  /// 状態を使うときは、このずれに気をつける。
  void _start() {
    if (!mounted) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
      // 日時選択などの下に作られた。選んだ内容を残し、メニューにも進まない。
      setState(() => _pendingMenuId = null);
      return;
    }
    ref.invalidate(reservationFlowProvider);
    _started = true;
    _openPendingMenu();
  }

  /// [_pendingMenuId] のメニューを選んで、日時選択に置き換えて進む。
  void _openPendingMenu() {
    // 「予約する」タブなどで別のページに替わり、閉じる途中の画面は何もしない。
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final menuId = _pendingMenuId;
    final menus = ref.read(publishedMenusProvider);
    if (!_started || menuId == null || !menus.hasValue) return;
    final menu = menus.requireValue.where((menu) => menu.id == menuId);
    if (menu.isEmpty) {
      setState(() => _pendingMenuId = null);
      return;
    }
    _pendingMenuId = null;
    // 前に選んでいたメニュー・日時は残さず、このメニューで始める。
    ref.invalidate(reservationFlowProvider);
    ref.read(reservationFlowProvider.notifier).selectMenu(menu.first);
    // `go` で開くと、画面の積み重ねは「メニュー選択 → 日時選択」になり、「戻る」で
    // `?menuId=` の付かないメニュー選択に戻る（#33 要件 11）。Web の履歴には、
    // 新しい項目を足さずに置き換えるよう `Router.neglect` で包む。
    Router.neglect(context, () => context.go(AppRoutes.reserveDatetime));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final menus = ref.watch(publishedMenusProvider);
    ref.listen(publishedMenusProvider, (previous, next) {
      if (_pendingMenuId == null || !next.hasValue) return;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingMenu());
    });
    // 選ぶメニューが決まるまでは、一覧を出さずに読み込み中のままにする
    // （日時選択に進むときに、一覧を一瞬出さない）。失敗は失敗の表示にする。
    final shown = _pendingMenuId != null && !menus.hasError
        ? const AsyncLoading<List<Menu>>()
        : menus;
    // 下の欄は、本文が一覧を出しているときだけ出す（失敗・読み込み中の表示と
    // そろえる。前の値が残ったままのエラーでも、「日時を選ぶ」を出さない）。
    final listed = AsyncSection.showsData(shown) ? shown.requireValue : null;
    return Scaffold(
      appBar: AppTopBar(
        title: l10n.reserveFlowTitle,
        onBack: () => context.go(AppRoutes.home),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppReservationSteps(current: ReservationStep.menu),
          Expanded(
            child: AsyncSection(
              value: shown,
              onRetry: () => ref.invalidate(publishedMenusProvider),
              data: (menus) => _MenuList(menus: menus),
            ),
          ),
        ],
      ),
      // 画面下部の通知は、この欄の上に出る（ボタンに重ならない、#53）。
      bottomNavigationBar: listed == null || listed.isEmpty
          ? null
          : _NextBar(menus: listed),
    );
  }
}

/// 選んでいるメニュー（予約の流れで選んだ ID の、今の公開中のメニュー）。
///
/// 選んだあとにメニューが非公開になったときは、選んでいないことにする。予約が
/// 完了した流れ（完了画面から戻ったとき）のメニューも、選んでいないことにする。
Menu? _selectedOf(WidgetRef ref, List<Menu> menus) {
  final id = ref.watch(
    reservationFlowProvider.select((d) => d.completed ? null : d.menu?.id),
  );
  if (id == null) return null;
  return menus.where((menu) => menu.id == id).firstOrNull;
}

class _MenuList extends ConsumerWidget {
  const _MenuList({required this.menus});

  final List<Menu> menus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final selected = _selectedOf(ref, menus);
    const padding = AppSizes.pagePadding;
    return ListView(
      // 下の欄がないとき（メニューがないとき）は、MediaQuery の下の余白
      // （下のタブの中では 0）を足す。下の欄があるときは、その欄が余白を受け持つ。
      padding: padding.copyWith(
        bottom: padding.bottom + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.selectMenuHeading,
            style: const TextStyle(
              fontFamily: AppFonts.heading,
              fontFamilyFallback: AppFonts.headingFallback,
              fontSize: AppSizes.bookingHeadingFontSize,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
        const SizedBox(height: AppSizes.bookingMenuGap),
        if (menus.isEmpty)
          Padding(
            key: MenuSelectionKeys.empty,
            padding: const EdgeInsets.symmetric(
              vertical: AppSizes.bookingMenuGap * 2,
            ),
            child: Text(
              l10n.noMenusAvailable,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.sub),
            ),
          ),
        for (final (index, menu) in menus.indexed) ...[
          if (index > 0) const SizedBox(height: AppSizes.menuOptionGap),
          MenuOptionCard(
            key: MenuSelectionKeys.card(menu.id),
            menu: menu,
            selected: menu.id == selected?.id,
            onTap: () =>
                ref.read(reservationFlowProvider.notifier).selectMenu(menu),
          ),
        ],
        // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
        const SnackBarInsetSpacer(),
      ],
    );
  }
}

/// 下の欄: 「選択中」のメニューと「日時を選ぶ」。
class _NextBar extends ConsumerStatefulWidget {
  const _NextBar({required this.menus});

  final List<Menu> menus;

  @override
  ConsumerState<_NextBar> createState() => _NextBarState();
}

class _NextBarState extends ConsumerState<_NextBar> with SingleNavigation {
  void _open(Menu menu) => navigateOnce(() {
    // 選んだあとにスタッフが料金などを変えていたら、今のメニューで進む
    // （同じ ID なので、選んでいた日時は残る）。
    ref.read(reservationFlowProvider.notifier).selectMenu(menu);
    // 積み重ねて開き、日時選択の「戻る」でメニュー選択に戻れるようにする。
    unawaited(context.push(AppRoutes.reserveDatetime));
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final selected = _selectedOf(ref, widget.menus);
    return BookingActionBar(
      label: l10n.selectedMenuLabel,
      value: Text(
        selected == null
            ? l10n.notSelected
            : l10n.menuNameWithDuration(
                selected.name,
                l10n.menuDuration(selected.durationMinutes),
              ),
        key: MenuSelectionKeys.selected,
        textAlign: TextAlign.end,
        style: TextStyle(
          fontSize: AppSizes.bookingActionBarFontSize,
          fontWeight: FontWeight.w700,
          color: selected == null ? AppColors.sub : AppColors.ink,
        ),
      ),
      button: AppPrimaryButton(
        key: MenuSelectionKeys.next,
        label: l10n.selectDatetimeButton,
        onPressed: selected == null ? null : () => _open(selected),
      ),
    );
  }
}
