import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_view.dart';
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

class _MenuListState extends ConsumerState<_MenuList> {
  /// 日時選択を開いている間は `true`。二度押しで画面を 2 枚積まないため。
  bool _opening = false;

  Future<void> _open(Menu menu) async {
    if (_opening) return;
    _opening = true;
    ref.read(reservationFlowProvider.notifier).selectMenu(menu);
    try {
      // 積み重ねて開き、日時選択の「戻る」でメニュー選択に戻れるようにする。
      // 戻ってくるまで（push の Future が終わるまで）、次の操作を受け付けない。
      await context.push(AppRoutes.reserveDatetime);
    } finally {
      if (mounted) _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final menus = widget.menus;
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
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
            child: _MenuCard(
              menu: menu,
              onTap: () => unawaited(_open(menu)),
            ),
          ),
      ],
    );
  }
}

/// メニューのカード。画像・名前・所要時間・料金を並べる。
class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.menu, required this.onTap});

  final Menu menu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    const radius = BorderRadius.all(Radius.circular(20));
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: MenuSelectionKeys.card(menu.id),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            spacing: 14,
            children: [
              MenuImageView(
                image: menu.image,
                width: 112,
                borderRadius: const BorderRadius.all(Radius.circular(14)),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text(
                      menu.name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 2, 10, 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 4,
                          children: [
                            const Icon(Icons.schedule, size: 15),
                            Text(
                              l10n.menuDuration(menu.durationMinutes),
                              style: const TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Text(
                      l10n.menuPrice(menu.priceYen),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.price,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: colors.outline),
            ],
          ),
        ),
      ),
    );
  }
}
