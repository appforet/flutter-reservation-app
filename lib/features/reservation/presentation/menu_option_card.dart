import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// メニュー選択のカード。画像の置き場・名前・所要時間と料金・選択の印を並べ、押すと
/// [onTap] を呼ぶ。選んでいるカードは、メインの色の枠線と薄い地にする。
///
/// 押す対象の Key は、画面が [key] に渡す（カード全体が押せる）。
///
/// デザイン案: docs/design/BookMenu.dc.html のメニューのボタン
/// （`padding:14px;border-radius:16px;gap:14px`、画像の置き場は 72×72・角丸 12、
/// 選択の印は 24×24）
class MenuOptionCard extends StatelessWidget {
  const MenuOptionCard({
    required this.menu,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final Menu menu;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? AppColors.soft : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(AppSizes.cardRadius),
          ),
          side: selected
              ? const BorderSide(
                  color: AppColors.primary,
                  width: AppSizes.menuOptionSelectedBorderWidth,
                )
              : const BorderSide(color: AppColors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            // 枠線は中身の上に描くので、太さが変わっても中身の位置は動かない。
            padding: const EdgeInsets.all(AppSizes.menuOptionPadding),
            child: Row(
              spacing: AppSizes.menuOptionContentGap,
              children: [
                const _ImagePlaceholder(),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSizes.menuOptionTextGap,
                    children: [
                      Text(
                        menu.name,
                        style: const TextStyle(
                          fontSize: AppSizes.menuOptionNameFontSize,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        l10n.menuOptionSummary(
                          l10n.menuDuration(menu.durationMinutes),
                          menu.priceYen,
                        ),
                        style: const TextStyle(
                          fontSize: AppSizes.menuOptionSummaryFontSize,
                          fontWeight: FontWeight.w700,
                          color: AppColors.pd,
                        ),
                      ),
                    ],
                  ),
                ),
                _Radio(selected: selected),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// メニューの画像の置き場（72×72、薄い緑の地に画像のアイコンと「画像」）。
///
/// デザイン案のとおり、画像はまだ出さず、置き場だけを出す。
class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      width: AppSizes.menuOptionImageSize,
      height: AppSizes.menuOptionImageSize,
      decoration: BoxDecoration(
        color: AppColors.soft,
        borderRadius: BorderRadius.circular(AppSizes.menuOptionImageRadius),
      ),
      // 置き場の大きさは決まっているので、文字は大きくしない。
      child: ExcludeSemantics(
        child: MediaQuery.withNoTextScaling(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: AppSizes.menuImagePlaceholderGap,
            children: [
              const AppIcon(
                AppIconGlyph.image,
                size: AppSizes.smallIconSize,
                color: AppColors.pd,
              ),
              Text(
                l10n.menuImagePlaceholder,
                style: const TextStyle(
                  fontSize: AppSizes.menuImagePlaceholderFontSize,
                  fontWeight: FontWeight.w500,
                  color: AppColors.pd,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 選択の印（丸）。選んでいるときは、枠線をメインの色にし、中に点を置く。
class _Radio extends StatelessWidget {
  const _Radio({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppSizes.radioSize,
      height: AppSizes.radioSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.surface,
        border: Border.all(
          color: selected ? AppColors.primary : AppColors.line,
          width: AppSizes.radioBorderWidth,
        ),
      ),
      child: selected
          ? const DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary,
              ),
              child: SizedBox.square(dimension: AppSizes.radioDotSize),
            )
          : null,
    );
  }
}
