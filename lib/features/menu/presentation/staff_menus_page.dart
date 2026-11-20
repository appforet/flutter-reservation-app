import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/presentation/menu_admin_providers.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_view.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// メニュー一覧の Key（文言の変更で壊れないもの）。
abstract final class StaffMenusKeys {
  static const list = Key('staffMenus.list');
  static const add = Key('staffMenus.add');

  /// [menuId] のメニューの行。
  static Key row(String menuId) => ValueKey('staffMenus.row:$menuId');

  /// [menuId] のメニューの「非公開」の印。
  static Key unpublished(String menuId) =>
      ValueKey('staffMenus.unpublished:$menuId');
}

/// メニュー一覧（`/staff/settings/menus`、要件 55・56）。
///
/// 追加した順に、画像・名前・所要時間と料金を並べ、非公開のメニューには「非公開」と
/// 付ける。行を押すとメニューの編集に、右下の「メニューを追加」でメニューの追加に進む。
class StaffMenusPage extends ConsumerWidget {
  const StaffMenusPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.menusTitle),
        actions: const [AccountMenuButton()],
      ),
      body: AsyncSection(
        value: ref.watch(staffMenusProvider),
        onRetry: () => ref.invalidate(staffMenusProvider),
        data: (menus) => ListView(
          key: StaffMenusKeys.list,
          // 最後の行が、浮いた「メニューを追加」のボタンに隠れないよう、下を空ける。
          // 浮いたタブバーのぶんは、外枠が渡す下の余白を足す（ボタンはその上に置かれる）。
          padding: EdgeInsets.only(
            bottom: 88 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            for (final menu in menus)
              _MenuRow(
                key: StaffMenusKeys.row(menu.id),
                menu: menu,
                onTap: () => context.go(AppRoutes.staffMenuEdit(menu.id)),
              ),
            // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
            const SnackBarInsetSpacer(),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: StaffMenusKeys.add,
        onPressed: () => context.go(AppRoutes.staffMenuNew),
        icon: const Icon(Icons.add),
        label: Text(l10n.addMenu),
      ),
    );
  }
}

/// メニュー一覧の 1 行。非公開のメニューは、文字と画像を薄くして「非公開」と付ける。
class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.menu, required this.onTap, super.key});

  final Menu menu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final hidden = !menu.isPublished;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 76),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.outlineVariant)),
        ),
        child: Row(
          spacing: 12,
          children: [
            Opacity(
              opacity: hidden ? 0.6 : 1,
              child: MenuImageView(image: menu.image, width: 64),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    menu.name,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: hidden ? colors.onSurfaceVariant : null,
                    ),
                  ),
                  Text(
                    l10n.menuListDetail(
                      l10n.menuDuration(menu.durationMinutes),
                      menu.priceYen,
                    ),
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (hidden)
              DecoratedBox(
                key: StaffMenusKeys.unpublished(menu.id),
                decoration: BoxDecoration(
                  border: Border.all(color: colors.outline),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 2,
                  ),
                  child: Text(
                    l10n.unpublishedBadge,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
