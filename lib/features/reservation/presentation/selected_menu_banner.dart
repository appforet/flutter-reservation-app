import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_view.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 選んだメニューの帯（画像・名前・所要時間・料金、#33 要件 29）。
/// 色は「画面の構成」の色の表の「選んだメニューの帯」（ミント）。
class SelectedMenuBanner extends StatelessWidget {
  const SelectedMenuBanner({required this.menu, super.key});

  final Menu menu;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          spacing: 12,
          children: [
            // 幅を決めておく。画像を読み込む前に帯の高さを問い合わせられても
            // （日時選択の本文全体の高さを求めるとき、#60）、画像のぶんを数える。
            SizedBox(
              width: 64,
              child: MenuImageView(
                image: menu.image,
                width: 64,
                borderRadius: const BorderRadius.all(Radius.circular(10)),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    menu.name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                  Wrap(
                    spacing: 10,
                    children: [
                      Text(
                        l10n.menuDuration(menu.durationMinutes),
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                      Text(
                        l10n.menuPrice(menu.priceYen),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.price,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
