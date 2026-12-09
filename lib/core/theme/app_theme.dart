import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';

/// アプリの見た目。配色「森グリーン」（[AppColors]）と同梱のフォント（[AppFonts]）、
/// デザイン案の寸法（[AppSizes]）から、Material 3 のテーマを作る（技術的な決定 1・2）。
///
/// Material の標準の部品（`FilledButton`・`TextField` など）も、このテーマで
/// デザイン案の部品に近い見た目になる。デザイン案の部品そのものは `lib/core/widgets/` にある。
abstract final class AppTheme {
  /// 主ボタンの見た目（要件 7）。地の色・文字の色・最小の大きさ・角・文字をここだけで決める。
  ///
  /// テーマの `filledButtonTheme` と、主ボタンの部品（`AppPrimaryButton`・`SaveButton`）が
  /// 使う。部品ごとに違う指定（内側の余白・最小の大きさ・地の色）は、各部品が
  /// `primaryButtonStyle.copyWith(...)` で差し替える。
  ///
  /// デザイン案: `min-height:54px;border-radius:14px;background:primary;`
  /// `font-size:16px;font-weight:700`
  static final ButtonStyle primaryButtonStyle = FilledButton.styleFrom(
    backgroundColor: AppColors.primary,
    foregroundColor: AppColors.onp,
    minimumSize: const Size(AppSizes.tapTarget, AppSizes.primaryButtonHeight),
    shape: _buttonShape,
    textStyle: _buttonText,
  );

  static const _buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(AppSizes.buttonRadius)),
  );

  static const _buttonText = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: AppSizes.buttonFontSize,
    fontWeight: AppSizes.buttonFontWeight,
  );

  static ThemeData light() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.primary,
      onPrimary: AppColors.onp,
      primaryContainer: AppColors.soft,
      onPrimaryContainer: AppColors.pd,
      secondary: AppColors.pd,
      onSecondary: AppColors.onp,
      secondaryContainer: AppColors.soft,
      onSecondaryContainer: AppColors.pd,
      tertiary: AppColors.accent,
      onTertiary: AppColors.onp,
      tertiaryContainer: AppColors.accentSoft,
      onTertiaryContainer: AppColors.accentText,
      error: AppColors.accent,
      onError: AppColors.onp,
      errorContainer: AppColors.accentSoft,
      onErrorContainer: AppColors.accentText,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.sub,
      surfaceContainerLowest: AppColors.surface,
      surfaceContainerLow: AppColors.surface,
      surfaceContainer: AppColors.bg,
      surfaceContainerHigh: AppColors.soft,
      surfaceContainerHighest: AppColors.soft,
      outline: AppColors.line,
      outlineVariant: AppColors.line,
      inverseSurface: AppColors.ink,
      onInverseSurface: AppColors.surface,
      inversePrimary: AppColors.soft,
      shadow: AppColors.ink,
      scrim: AppColors.ink,
      surfaceTint: AppColors.surface,
    );

    final base = ThemeData(
      colorScheme: colorScheme,
      fontFamily: AppFonts.body,
    );
    const heading = TextStyle(
      fontFamily: AppFonts.heading,
      fontFamilyFallback: AppFonts.headingFallback,
      fontWeight: FontWeight.w700,
    );
    final textTheme = base.textTheme
        .copyWith(
          displayLarge: base.textTheme.displayLarge?.merge(heading),
          displayMedium: base.textTheme.displayMedium?.merge(heading),
          displaySmall: base.textTheme.displaySmall?.merge(heading),
          headlineLarge: base.textTheme.headlineLarge?.merge(heading),
          headlineMedium: base.textTheme.headlineMedium?.merge(heading),
          headlineSmall: base.textTheme.headlineSmall?.merge(heading),
          titleLarge: base.textTheme.titleLarge?.merge(heading),
        )
        .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink);

    OutlineInputBorder inputBorder(
      Color color, [
      double width = AppSizes.inputBorderWidth,
    ]) => OutlineInputBorder(
      borderRadius: const BorderRadius.all(
        Radius.circular(AppSizes.inputRadius),
      ),
      borderSide: BorderSide(color: color, width: width),
    );

    return base.copyWith(
      scaffoldBackgroundColor: AppColors.bg,
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: AppFonts.heading,
          fontFamilyFallback: AppFonts.headingFallback,
          fontSize: AppSizes.topBarTitleFontSize,
          fontWeight: FontWeight.w700,
          color: AppColors.ink,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: primaryButtonStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.pd,
          minimumSize: const Size(
            AppSizes.tapTarget,
            AppSizes.outlinedButtonHeight,
          ),
          side: const BorderSide(
            color: AppColors.primary,
            width: AppSizes.outlinedButtonBorderWidth,
          ),
          shape: _buttonShape,
          textStyle: _buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.pd,
          minimumSize: const Size(AppSizes.tapTarget, AppSizes.tapTarget),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        constraints: const BoxConstraints(minHeight: AppSizes.inputHeight),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSizes.inputHorizontalPadding,
          vertical: AppSizes.inputVerticalPadding,
        ),
        hintStyle: const TextStyle(color: AppColors.hint),
        border: inputBorder(AppColors.line),
        enabledBorder: inputBorder(AppColors.line),
        focusedBorder: inputBorder(
          AppColors.primary,
          AppSizes.inputFocusedBorderWidth,
        ),
        errorBorder: inputBorder(AppColors.accent),
        focusedErrorBorder: inputBorder(
          AppColors.accent,
          AppSizes.inputFocusedBorderWidth,
        ),
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppSizes.cardRadius)),
          side: BorderSide(color: AppColors.line),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.line,
        space: AppSizes.dividerThickness,
      ),
    );
  }
}
