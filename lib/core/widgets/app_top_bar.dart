import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';

/// 上部のバー（要件 7）。左に戻る、真ん中に題名、右に部品を 1 つ置ける。
///
/// `Scaffold.appBar` に置く。戻る（[onBack]）を渡さないと、左は空けておく
/// （題名が真ん中に来るように）。
///
/// デザイン案: 各画面の上部（`padding:8px`、戻るは 44×44・角丸 12、
/// h1 `font-size:17px;font-weight:700` Zen Maru Gothic）
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTopBar({
    required this.title,
    this.onBack,
    this.trailing,
    this.backKey = AppTopBarKeys.back,
    super.key,
  });

  final String title;

  /// 戻るを押したときの処理。`null` なら戻るを出さない。
  final VoidCallback? onBack;

  /// 右に置く部品（44×44 以上にする）。
  final Widget? trailing;

  /// 戻るの Key。
  final Key backKey;

  /// 題名の文字を大きくする上限（文字の大きさの設定の倍率）。
  static const double maxTitleTextScale = 1.34;

  @override
  Size get preferredSize =>
      const Size.fromHeight(AppSizes.tapTarget + AppSizes.topBarPadding * 2);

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
                // 高さが決まっているので、題名の文字は、Material の AppBar と同じく
                // 1.34 倍までしか大きくしない（それより大きいと、バーからはみ出す）。
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: AppTopBar.maxTitleTextScale,
                  child: Semantics(
                    header: true,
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
                ),
              ),
              trailing ?? slot,
            ],
          ),
        ),
      ),
    );
  }
}

/// [AppTopBar] の部品の Key（テストで使う）。
abstract final class AppTopBarKeys {
  static const back = Key('appTopBar.back');
}
