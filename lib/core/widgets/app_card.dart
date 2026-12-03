import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';

/// カードの種類。
enum AppCardTone {
  /// 白の地に line の枠線。予約履歴・メニュー・予約の詳細など。
  outlined,

  /// メインの薄い色の地（枠線なし）。マイページの「ご予約中」など、目立たせたい 1 枚。
  soft,
}

/// カード（要件 7）。角丸 16 の地に中身を置く。[onTap] を渡すと押せる。
///
/// デザイン案: `background:surface;border:1px solid line;border-radius:16px` と
/// docs/2-basic-design/design/MyPage.dc.html の「ご予約中」（`background:soft;border-radius:16px`）
class AppCard extends StatelessWidget {
  const AppCard({
    required this.child,
    this.tone = AppCardTone.outlined,
    this.padding = AppSizes.cardPadding,
    this.onTap,
    super.key,
  });

  final Widget child;
  final AppCardTone tone;
  final EdgeInsetsGeometry padding;

  /// 押したときの処理。`null` なら押せない（ただの入れ物）。
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.all(
        Radius.circular(AppSizes.cardRadius),
      ),
      side: switch (tone) {
        AppCardTone.outlined => const BorderSide(
          color: AppColors.line,
        ),
        AppCardTone.soft => BorderSide.none,
      },
    );
    final content = Padding(padding: padding, child: child);
    return Material(
      color: switch (tone) {
        AppCardTone.outlined => AppColors.surface,
        AppCardTone.soft => AppColors.soft,
      },
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}
