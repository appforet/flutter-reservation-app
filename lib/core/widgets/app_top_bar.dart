import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';

/// 上部のバー（要件 7）。左に戻る、真ん中に題名、右に部品を 1 つ置ける。
///
/// `Scaffold.appBar` に置く。戻る（[onBack]）を渡さないと、左は空けておく
/// （題名が真ん中に来るように）。題名（[title]）を渡さないと、戻るだけのバーになる。
///
/// デザイン案: 各画面の上部（`padding:8px`、戻るは 44×44・角丸 12、
/// h1 `font-size:17px;font-weight:700` Zen Maru Gothic）
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTopBar({
    this.title,
    this.onBack,
    this.trailing,
    this.badge,
    this.backKey = AppTopBarKeys.back,
    super.key,
  });

  /// 題名。`null` なら題名を出さず、読み上げの見出しも作らない（ログイン画面のように、
  /// デザイン案の上部のバーが戻るだけの画面）。
  final String? title;

  /// 戻るを押したときの処理。`null` なら戻るを出さない。
  final VoidCallback? onBack;

  /// 右に置く部品（44×44 以上にする）。
  final Widget? trailing;

  /// 題名の右に付ける印（スタッフの画面の「管理者」）。`null` なら付けない。
  ///
  /// デザイン案: docs/2-basic-design/design/AdminSchedule.dc.html などの管理者の画面の h1 の中の印
  final String? badge;

  /// 戻るの Key。
  final Key backKey;

  /// 題名の文字を大きくする上限（文字の大きさの設定の倍率）。
  static const double maxTitleTextScale = 1.34;

  @override
  Size get preferredSize => const Size.fromHeight(AppSizes.topBarHeight);

  @override
  Widget build(BuildContext context) {
    final back = onBack;
    const slot = SizedBox.square(dimension: AppSizes.tapTarget);
    return Material(
      color: AppColors.bg,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.topBarPadding),
          child: Row(
            children: [
              if (back == null)
                slot
              else
                IconButton(
                  key: backKey,
                  onPressed: back,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: const AppIcon(AppIconGlyph.chevronLeft),
                  iconSize: AppSizes.topBarIconSize,
                  color: AppColors.ink,
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(AppSizes.tapTarget),
                    // デザイン案のとおり 44×44 にする（Material の既定の 48 に広げない）。
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(
                        Radius.circular(AppSizes.topBarButtonRadius),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: switch (title) {
                  final title? => _Title(title: title, badge: badge),
                  null => const SizedBox.shrink(),
                },
              ),
              trailing ?? slot,
            ],
          ),
        ),
      ),
    );
  }
}

/// 上部のバーの題名（読み上げでは見出し）と、題名の右の印。
class _Title extends StatelessWidget {
  const _Title({required this.title, required this.badge});

  final String title;
  final String? badge;

  @override
  Widget build(BuildContext context) =>
      // 高さが決まっているので、題名の文字は、Material の AppBar と同じく
      // 1.34 倍までしか大きくしない（それより大きいと、バーからはみ出す）。
      MediaQuery.withClampedTextScaling(
        maxScaleFactor: AppTopBar.maxTitleTextScale,
        child: Semantics(
          header: true,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: AppSizes.topBarBadgeGap,
            children: [
              Flexible(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.heading,
                    fontFamilyFallback: AppFonts.headingFallback,
                    fontSize: AppSizes.topBarTitleFontSize,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              if (badge case final badge?) _TopBarBadge(badge),
            ],
          ),
        ),
      );
}

/// 題名の右の印。ink の地に surface の文字。
class _TopBarBadge extends StatelessWidget {
  const _TopBarBadge(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.ink,
      borderRadius: BorderRadius.all(
        Radius.circular(AppSizes.topBarBadgeRadius),
      ),
    ),
    child: Padding(
      padding: AppSizes.topBarBadgePadding,
      child: Text(
        label,
        maxLines: 1,
        style: const TextStyle(
          fontFamily: AppFonts.body,
          fontSize: AppSizes.topBarBadgeFontSize,
          fontWeight: FontWeight.w700,
          color: AppColors.surface,
        ),
      ),
    ),
  );
}

/// [AppTopBar] の部品の Key（テストで使う）。
abstract final class AppTopBarKeys {
  static const back = Key('appTopBar.back');
}
