import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_card.dart';
import 'package:reservation_app/core/widgets/app_status_badge.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/presentation/menu_admin_providers.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_view.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// メニュー管理の Key（文言の変更で壊れないもの）。
abstract final class StaffMenusKeys {
  static const list = Key('staffMenus.list');
  static const add = Key('staffMenus.add');

  /// [menuId] のメニューの行。
  static Key row(String menuId) => ValueKey('staffMenus.row:$menuId');

  /// [menuId] のメニューの「非公開」の印。
  static Key unpublished(String menuId) =>
      ValueKey('staffMenus.unpublished:$menuId');
}

/// メニュー管理（`/staff/menus`、要件 55・56、#99）。
///
/// デザイン案: docs/design/AdminMenu.dc.html
///
/// 上に「新しいメニューを登録」、その下のカードに、追加した順に画像・名前・所要時間と
/// 料金を並べる。非公開のメニューには「非公開」と付ける（公開の切り替え・並び替え・
/// 「初回」の印は、後続のメニューの Spec で足す）。行を押すとメニュー登録（編集）に、
/// 「新しいメニューを登録」でメニュー登録（追加）に進む。
class StaffMenusPage extends ConsumerWidget {
  const StaffMenusPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppTopBar(title: l10n.menusTitle, titleBadge: l10n.adminBadge),
      body: ListView(
        // 下は、浮いたタブバーのぶんの余白（外枠が渡す）を足す。
        padding: AppSizes.pagePadding.add(
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        ),
        children: [
          // 読み込めなかったときも、メニューの追加には進める。
          AppPrimaryButton(
            key: StaffMenusKeys.add,
            label: l10n.addMenu,
            icon: Icons.add_rounded,
            onPressed: () => context.go(AppRoutes.staffMenuNew),
          ),
          const SizedBox(height: AppSizes.menuListGap),
          AsyncSection(
            value: ref.watch(staffMenusProvider),
            onRetry: () => ref.invalidate(staffMenusProvider),
            data: (menus) => _MenuList(key: StaffMenusKeys.list, menus: menus),
          ),
          // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
          const SnackBarInsetSpacer(),
        ],
      ),
    );
  }
}

/// メニューの行を並べたカード。メニューが 1 つもなければ何も出さない。
class _MenuList extends StatelessWidget {
  const _MenuList({required this.menus, super.key});

  final List<Menu> menus;

  @override
  Widget build(BuildContext context) {
    if (menus.isEmpty) return const SizedBox.shrink();
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (index, menu) in menus.indexed) ...[
            if (index > 0)
              const Divider(
                height: 1,
                thickness: 1,
                indent: AppSizes.menuRowDividerIndent,
                color: AppColors.line,
              ),
            _MenuRow(
              key: StaffMenusKeys.row(menu.id),
              menu: menu,
              onTap: () => context.go(AppRoutes.staffMenuEdit(menu.id)),
            ),
          ],
        ],
      ),
    );
  }
}

/// メニュー管理の 1 行。非公開のメニューは、名前を補足の色にして「非公開」と付ける。
class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.menu, required this.onTap, super.key});

  final Menu menu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hidden = !menu.isPublished;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: AppSizes.menuRowPadding,
        child: Row(
          spacing: AppSizes.menuRowGap,
          children: [
            SizedBox.square(
              dimension: AppSizes.menuThumbnailSize,
              child: MenuImageView(
                image: menu.image,
                borderRadius: const BorderRadius.all(
                  Radius.circular(AppSizes.menuThumbnailRadius),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSizes.menuRowTextGap,
                children: [
                  Wrap(
                    spacing: AppSizes.menuRowBadgeGap,
                    runSpacing: AppSizes.menuRowTextGap,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        menu.name,
                        style: TextStyle(
                          fontSize: AppSizes.menuRowNameFontSize,
                          fontWeight: FontWeight.w700,
                          color: hidden ? AppColors.sub : AppColors.ink,
                        ),
                      ),
                      if (hidden)
                        AppStatusBadge(
                          key: StaffMenusKeys.unpublished(menu.id),
                          label: l10n.unpublishedBadge,
                          tone: AppBadgeTone.neutral,
                        ),
                    ],
                  ),
                  Text(
                    l10n.menuListDetail(
                      l10n.menuDuration(menu.durationMinutes),
                      menu.priceYen,
                    ),
                    style: const TextStyle(
                      fontSize: AppSizes.menuRowDetailFontSize,
                      color: AppColors.sub,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.sub),
          ],
        ),
      ),
    );
  }
}
