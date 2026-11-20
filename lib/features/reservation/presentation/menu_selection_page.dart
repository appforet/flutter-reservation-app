import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/single_navigation.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/presentation/menu_card.dart';
import 'package:reservation_app/features/reservation/presentation/availability_providers.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_steps.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// メニュー選択の Key（文言の変更で壊れないもの）。
abstract final class MenuSelectionKeys {
  static Key card(String menuId) => ValueKey('menuCard:$menuId');
  static const empty = Key('menuSelection.empty');
}

/// 予約の流れの 1: メニュー選択（`/reserve`、要件 25-1、#33 要件 25）。
class MenuSelectionPage extends ConsumerWidget {
  const MenuSelectionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.reserveTitle),
        actions: const [AccountMenuButton()],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ReservationSteps(current: ReservationStep.menu),
          Expanded(
            child: AsyncSection(
              value: ref.watch(publishedMenusProvider),
              onRetry: () => ref.invalidate(publishedMenusProvider),
              data: (menus) => _MenuList(menus: menus),
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuList extends ConsumerStatefulWidget {
  const _MenuList({required this.menus});

  final List<Menu> menus;

  @override
  ConsumerState<_MenuList> createState() => _MenuListState();
}

class _MenuListState extends ConsumerState<_MenuList> with SingleNavigation {
  void _open(Menu menu) => navigateOnce(() {
    ref.read(reservationFlowProvider.notifier).selectMenu(menu);
    // 積み重ねて開き、日時選択の「戻る」でメニュー選択に戻れるようにする。
    unawaited(context.push(AppRoutes.reserveDatetime));
  });

  @override
  Widget build(BuildContext context) {
    final menus = widget.menus;
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      // 下は、浮いたタブバーのぶんの余白（外枠が渡す）を足す。
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(
            l10n.selectMenuHeading,
            style: textTheme.titleMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (menus.isEmpty)
          Padding(
            key: MenuSelectionKeys.empty,
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(l10n.noMenusAvailable, textAlign: TextAlign.center),
          ),
        for (final menu in menus)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: MenuCard(
              key: MenuSelectionKeys.card(menu.id),
              menu: menu,
              onTap: () => _open(menu),
            ),
          ),
        // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
        const SnackBarInsetSpacer(),
      ],
    );
  }
}
