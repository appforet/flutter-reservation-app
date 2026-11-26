import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_placeholder.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// メニューのカード。画像の枠・名前・所要時間・料金（「6,000円（税込）」の形）を並べ、
/// 押すと [onTap] を呼ぶ。メニュー選択とホームで使う（#33 要件 10・25）。
///
/// 押す対象の Key は、各画面が [key] に渡す（カード全体が押せる）。
class MenuCard extends StatelessWidget {
  const MenuCard({
    required this.menu,
    required this.onTap,
    this.imageWidth = 112,
    super.key,
  });

  final Menu menu;
  final VoidCallback onTap;

  /// 画像の枠の幅（縦は横 4: 縦 3 で決まる）。
  final double imageWidth;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    const radius = BorderRadius.all(Radius.circular(20));
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            spacing: 14,
            children: [
              MenuImagePlaceholder(
                width: imageWidth,
                borderRadius: const BorderRadius.all(Radius.circular(14)),
                size: MenuImagePlaceholderSize.large,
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
                        color: AppColors.pd,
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
