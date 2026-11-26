import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// メニューの画像の枠の大きさの種類。
enum MenuImagePlaceholderSize {
  /// 小さい枠（メニュー管理の 56×56、メニュー選択の 72×72 など）。
  /// アイコン 20 と「画像」（10px）。
  small,

  /// 大きい枠（ホームのメニューのカードなど）。アイコン 26 と「メニュー画像」（12px）。
  large,
}

/// メニューの画像の代わりに出す枠（プレースホルダ）。メインの薄い色の地に、画像の
/// アイコンと「画像」の文字を置く（#99）。
///
/// メニューは画像を持たない（同梱の画像は #99 でやめ、画像のアップロードは後続の作業で
/// 足す）ので、メニューの画像を出す場所には、どこでもこの部品を置く。
/// ようこその写真の場所も、写真を持たないので、この枠（[label] に「メインビジュアル…」）に
/// する（#97）。
/// 飾りなので、読み上げでは読まない（メニュー名は各画面が文字で出す）。
///
/// デザイン案: docs/design/AdminMenu.dc.html・BookMenu.dc.html・Home.dc.html の
/// `background:soft;color:pd;gap:6px` の枠
class MenuImagePlaceholder extends StatelessWidget {
  const MenuImagePlaceholder({
    required this.width,
    this.height,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(AppSizes.menuThumbnailRadius),
    ),
    this.size = MenuImagePlaceholderSize.small,
    this.label,
    super.key,
  });

  /// 枠の幅。
  final double width;

  /// 枠の高さ。`null` なら横 4: 縦 3 の高さ。
  final double? height;

  final BorderRadius borderRadius;
  final MenuImagePlaceholderSize size;

  /// 枠の文字。`null` なら [size] の文字（「画像」「メニュー画像」）。
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (sizeLabel, iconSize, fontSize) = switch (size) {
      MenuImagePlaceholderSize.small => (
        l10n.menuImagePlaceholder,
        AppSizes.placeholderIconSize,
        AppSizes.placeholderLabelFontSize,
      ),
      MenuImagePlaceholderSize.large => (
        l10n.menuImagePlaceholderLarge,
        AppSizes.placeholderLargeIconSize,
        AppSizes.placeholderLargeLabelFontSize,
      ),
    };
    return ExcludeSemantics(
      child: Container(
        width: width,
        height: height ?? width * 3 / 4,
        decoration: BoxDecoration(
          color: AppColors.soft,
          borderRadius: borderRadius,
        ),
        padding: const EdgeInsets.all(AppSizes.placeholderPadding),
        // 文字を大きくしても枠からはみ出さないよう、収まる大きさまで縮める。
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSizes.placeholderGap,
            children: [
              AppIcon(AppIconGlyph.image, size: iconSize, color: AppColors.pd),
              Text(
                label ?? sizeLabel,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: fontSize,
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
