import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';

/// 状態のバッジの種類。
enum AppBadgeTone {
  /// メインの薄い色の地に濃い緑の文字。「予約確定」など。
  positive,

  /// 画面の地の色に枠線と補足の色の文字。「来店済み」「キャンセル」「非公開」など。
  neutral,

  /// 差し色の薄い地に差し色の文字。今は使っている所がない。
  attention,
}

/// 状態のバッジ（要件 7）。予約の状態などを小さな札で出す。
///
/// 札は 1 行で、幅が足りないときは末尾を「…」で省く。狭い `Row` に置くときは、
/// `Flexible` で包んで幅の上限を渡す（包まないと、文字を大きくしたときにはみ出す）。
///
/// デザイン案: docs/2-basic-design/design/MyPage.dc.html などの
/// `font-size:12px;font-weight:700;padding:3px 8px;border-radius:8px`
class AppStatusBadge extends StatelessWidget {
  const AppStatusBadge({required this.label, required this.tone, super.key});

  final String label;
  final AppBadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground, border) = switch (tone) {
      AppBadgeTone.positive => (AppColors.soft, AppColors.pd, null),
      AppBadgeTone.neutral => (AppColors.bg, AppColors.sub, AppColors.line),
      AppBadgeTone.attention => (
        AppColors.accentSoft,
        AppColors.accentText,
        null,
      ),
    };
    return Container(
      padding: AppSizes.badgePadding,
      decoration: BoxDecoration(
        color: background,
        borderRadius: const BorderRadius.all(
          Radius.circular(AppSizes.badgeRadius),
        ),
        border: border == null ? null : Border.all(color: border),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: AppSizes.badgeFontSize,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }
}
