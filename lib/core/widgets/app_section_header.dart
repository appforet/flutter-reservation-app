import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';

/// セクションの見出し（要件 7）。左に見出し、右に「一覧」「予約一覧」などのリンクを置ける。
///
/// デザイン案: docs/2-basic-design/design/Home.dc.html の「メニュー」「お知らせ」の見出し
/// （h2 `font-size:18px`、リンク
/// `font-size:13px;font-weight:500;color:pd;min-height:44px`）
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    required this.title,
    this.linkLabel,
    this.onLinkTap,
    this.linkKey,
    super.key,
  }) : assert(
         (linkLabel == null) == (onLinkTap == null),
         'リンクの文言と押したときの処理は、両方渡すか、両方渡さない',
       );

  final String title;

  /// 右のリンクの文言（「一覧」「予約一覧」など）。
  final String? linkLabel;

  /// 右のリンクを押したときの処理。
  final VoidCallback? onLinkTap;

  /// 右のリンクの Key。
  final Key? linkKey;

  @override
  Widget build(BuildContext context) {
    final link = linkLabel;
    return Row(
      spacing: AppSizes.sectionHeaderGap,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(
                fontFamily: AppFonts.heading,
                fontFamilyFallback: AppFonts.headingFallback,
                fontSize: AppSizes.sectionTitleFontSize,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
        ),
        if (link != null)
          Semantics(
            link: true,
            child: InkWell(
              key: linkKey,
              onTap: onLinkTap,
              borderRadius: const BorderRadius.all(
                Radius.circular(AppSizes.sectionLinkRadius),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: AppSizes.tapTarget,
                  minHeight: AppSizes.tapTarget,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSizes.sectionLinkIconGap,
                  children: [
                    Text(
                      link,
                      style: const TextStyle(
                        fontSize: AppSizes.sectionLinkFontSize,
                        fontWeight: FontWeight.w500,
                        color: AppColors.pd,
                      ),
                    ),
                    const AppIcon(
                      AppIconGlyph.chevronRight,
                      size: AppSizes.sectionLinkIconSize,
                      color: AppColors.pd,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
