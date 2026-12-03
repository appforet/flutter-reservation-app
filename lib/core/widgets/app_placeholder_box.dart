import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';

/// まだ中身のないもの（写真・地図など）の代わりに出す枠。メインの薄い色の地に、
/// アイコンと文字を置く。
///
/// メニューの画像の枠（`MenuImagePlaceholder`）と、お店の画面の地図・院長の写真・
/// 院内の様子の枠（#150）で使う。見た目はこの部品 1 か所で決める。
///
/// 飾りなので、読み上げでは何も読まない（「地図（Googleマップ埋め込み）」などの
/// 文字を読むと、地図があるように聞こえるため）。中身の説明は、使う画面が見出しや
/// 文字で出す。
///
/// デザイン案: docs/2-basic-design/design/*.dc.html の `background:soft;color:pd;gap:6px` の枠
class AppPlaceholderBox extends StatelessWidget {
  const AppPlaceholderBox({
    required this.glyph,
    required this.label,
    required this.iconSize,
    required this.fontSize,
    required this.height,
    required this.borderRadius,
    this.width,
    super.key,
  });

  final AppIconGlyph glyph;
  final String label;
  final double iconSize;
  final double fontSize;
  final double height;
  final BorderRadius borderRadius;

  /// 枠の幅。`null` なら親の幅いっぱい（親が幅を決めるとき）。
  final double? width;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: width,
      height: height,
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
            AppIcon(glyph, size: iconSize, color: AppColors.pd),
            Text(
              label,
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
