import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';

/// 主ボタン（要件 5・7）。メインの色の地に白の文字で、横幅いっぱいに広がる。
///
/// 高さ 54 は最小の値で、文字の大きさを上げると、文字を折り返してボタンが伸びる。
///
/// デザイン案: 各画面の「予約する」「確認画面へ」「ログイン」など
/// （`min-height:54px;border-radius:14px;background:primary;`
/// `font-size:16px;font-weight:700`）
class AppPrimaryButton extends StatelessWidget {
  const AppPrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.glyph,
    this.busy = false,
    this.busyKey,
    this.backgroundColor = AppColors.primary,
    super.key,
  });

  final String label;

  /// 押したときの処理。`null` なら押せない。
  final VoidCallback? onPressed;

  /// 文字の前に置くアイコン。
  final IconData? icon;

  /// 文字の前に置く、デザイン案のアイコン（[icon] より先に使う）。
  final AppIconGlyph? glyph;

  /// 処理中か。処理中は押せず、アイコンの場所に進行表示を出す。
  final bool busy;

  /// 処理中の進行表示の Key。
  final Key? busyKey;

  /// 地の色。ふつうはメインの色。危険な操作のダイアログ（`app_dialog.dart`）は
  /// [AppColors.danger] を渡す。文字は白（[AppColors.onp]）のまま。
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: AppColors.onp,
          minimumSize: const Size(
            AppSizes.tapTarget,
            AppSizes.primaryButtonHeight,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(AppSizes.buttonRadius),
            ),
          ),
          textStyle: const TextStyle(
            fontFamily: AppFonts.body,
            fontSize: AppSizes.buttonFontSize,
            fontWeight: AppSizes.buttonFontWeight,
          ),
        ),
        onPressed: busy ? null : onPressed,
        child: _ButtonContent(
          label: label,
          icon: icon,
          glyph: glyph,
          busy: busy,
          busyKey: busyKey,
        ),
      ),
    );
  }
}

/// 枠線のボタンの種類。
enum AppOutlinedButtonTone {
  /// メインの色の枠線（1.5）と濃い緑の文字（16px 700）。「電話する」など。
  primary,

  /// 控えめな枠線（line、1）と本文の色の文字（15px 500）。「登録せずにお店を見る」など。
  neutral,
}

/// 枠線のボタン（要件 7）。白の地で、横幅いっぱいに広がる。
///
/// 高さ 52 は最小の値で、文字の大きさを上げると、文字を折り返してボタンが伸びる。
///
/// デザイン案: `height:52px;border-radius:14px;background:surface;`
/// `border:1.5px solid primary` と `border:1px solid line`
class AppOutlinedButton extends StatelessWidget {
  const AppOutlinedButton({
    required this.label,
    required this.onPressed,
    this.tone = AppOutlinedButtonTone.primary,
    this.icon,
    this.glyph,
    this.busy = false,
    this.busyKey,
    super.key,
  });

  final String label;

  /// 押したときの処理。`null` なら押せない。
  final VoidCallback? onPressed;

  final AppOutlinedButtonTone tone;

  /// 文字の前に置くアイコン。
  final IconData? icon;

  /// 文字の前に置く、デザイン案のアイコン（[icon] より先に使う）。
  final AppIconGlyph? glyph;

  /// 処理中か。処理中は押せず、アイコンの場所に進行表示を出す。
  final bool busy;

  /// 処理中の進行表示の Key。
  final Key? busyKey;

  @override
  Widget build(BuildContext context) {
    final (
      border,
      borderWidth,
      foreground,
      fontSize,
      fontWeight,
    ) = switch (tone) {
      AppOutlinedButtonTone.primary => (
        AppColors.primary,
        AppSizes.outlinedButtonBorderWidth,
        AppColors.pd,
        AppSizes.buttonFontSize,
        AppSizes.buttonFontWeight,
      ),
      AppOutlinedButtonTone.neutral => (
        AppColors.line,
        AppSizes.neutralButtonBorderWidth,
        AppColors.ink,
        AppSizes.neutralButtonFontSize,
        FontWeight.w500,
      ),
    };
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: foreground,
          minimumSize: const Size(
            AppSizes.tapTarget,
            AppSizes.outlinedButtonHeight,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: BorderSide(color: border, width: borderWidth),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(AppSizes.buttonRadius),
            ),
          ),
          textStyle: TextStyle(
            fontFamily: AppFonts.body,
            fontSize: fontSize,
            fontWeight: fontWeight,
          ),
        ),
        onPressed: busy ? null : onPressed,
        child: _ButtonContent(
          label: label,
          icon: icon,
          glyph: glyph,
          busy: busy,
          busyKey: busyKey,
        ),
      ),
    );
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.label,
    required this.icon,
    required this.glyph,
    this.busy = false,
    this.busyKey,
  });

  final String label;
  final IconData? icon;
  final AppIconGlyph? glyph;
  final bool busy;
  final Key? busyKey;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, textAlign: TextAlign.center);
    final glyph = this.glyph;
    if (icon == null && glyph == null && !busy) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSizes.buttonIconGap,
      children: [
        if (busy)
          SizedBox.square(
            key: busyKey,
            dimension: AppSizes.buttonIconSize,
            child: const CircularProgressIndicator(
              strokeWidth: AppSizes.buttonProgressStrokeWidth,
            ),
          )
        else if (glyph != null)
          AppIcon(glyph, size: AppSizes.buttonIconSize)
        else
          Icon(icon, size: AppSizes.buttonIconSize),
        Flexible(child: text),
      ],
    );
  }
}
