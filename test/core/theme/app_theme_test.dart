import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/app_theme.dart';

void main() {
  group('色（デザイン案の配色「森グリーン」）', () {
    test('12 色がデザイン案の値と同じ', () {
      expect(AppColors.bg, const Color(0xFFF5F7F2));
      expect(AppColors.surface, const Color(0xFFFFFFFF));
      expect(AppColors.ink, const Color(0xFF1F2A24));
      expect(AppColors.sub, const Color(0xFF56635B));
      expect(AppColors.primary, const Color(0xFF3D7A5A));
      expect(AppColors.pd, const Color(0xFF2C5C43));
      expect(AppColors.soft, const Color(0xFFE4EFE7));
      expect(AppColors.line, const Color(0xFFDCE3DD));
      expect(AppColors.accent, const Color(0xFFB4472E));
      expect(AppColors.accentSoft, const Color(0xFFF6E4DE));
      expect(AppColors.berry, const Color(0xFFEE8E72));
      expect(AppColors.onp, const Color(0xFFFFFFFF));
    });

    test('日時選択の表の土曜・日曜の見出しの色が、デザイン案（BookDate）の値と同じ', () {
      expect(AppColors.saturday, const Color(0xFF2F5D9A));
      expect(AppColors.sunday, const Color(0xFFB03A2E));
    });

    test('accentSoft の上の文字の色（デザイン案にない色）', () {
      expect(AppColors.accentText, const Color(0xFFA8422B));
    });

    group('文字と地の組み合わせは、コントラスト比が 4.5 以上（WCAG AA）', () {
      double contrast(Color a, Color b) {
        final la = a.computeLuminance();
        final lb = b.computeLuminance();
        return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
      }

      for (final (name, text, background) in [
        ('本文', AppColors.ink, AppColors.bg),
        ('補足', AppColors.sub, AppColors.bg),
        ('補足（白の地）', AppColors.sub, AppColors.surface),
        ('主ボタン', AppColors.onp, AppColors.primary),
        ('リンク・料金', AppColors.pd, AppColors.surface),
        ('「予約確定」の札', AppColors.pd, AppColors.soft),
        ('必須の印・「初回」の札', AppColors.accentText, AppColors.accentSoft),
        ('受け付けていないますの「-」', AppColors.sub, AppColors.line),
        ('エラーの文字（白の地）', AppColors.accent, AppColors.surface),
      ]) {
        test(name, () {
          expect(contrast(text, background), greaterThanOrEqualTo(4.5));
        });
      }
    });

    test('テーマの色は森グリーンの定数から作る', () {
      final theme = AppTheme.light();
      final scheme = theme.colorScheme;

      expect(theme.scaffoldBackgroundColor, AppColors.bg);
      expect(scheme.primary, AppColors.primary);
      expect(scheme.onPrimary, AppColors.onp);
      expect(scheme.surface, AppColors.surface);
      expect(scheme.onSurface, AppColors.ink);
      expect(scheme.onSurfaceVariant, AppColors.sub);
      expect(scheme.outline, AppColors.line);
      expect(scheme.outlineVariant, AppColors.line);
      expect(scheme.error, AppColors.accent);
    });
  });

  group('寸法（デザイン案の inline style の値）', () {
    test('主ボタンは高さ 54・角丸 14・16px 太字', () {
      expect(AppSizes.primaryButtonHeight, 54);
      expect(AppSizes.buttonRadius, 14);
      expect(AppSizes.buttonFontSize, 16);
      expect(AppSizes.buttonFontWeight, FontWeight.w700);
    });

    test('枠線のボタンは高さ 52・枠線 1.5（メインの色）または 1（line）', () {
      expect(AppSizes.outlinedButtonHeight, 52);
      expect(AppSizes.outlinedButtonBorderWidth, 1.5);
      expect(AppSizes.neutralButtonBorderWidth, 1);
      expect(AppSizes.neutralButtonFontSize, 15);
    });

    test('入力欄は高さ 52・角丸 12・枠線 1・左右の余白 14・16px', () {
      expect(AppSizes.inputHeight, 52);
      expect(AppSizes.inputRadius, 12);
      expect(AppSizes.inputBorderWidth, 1);
      expect(AppSizes.inputHorizontalPadding, 14);
      expect(AppSizes.inputFontSize, 16);
      expect(AppSizes.fieldLabelFontSize, 14);
      expect(AppSizes.fieldGap, 6);
      expect(AppSizes.helperFontSize, 12);
    });

    test('触れる部分は 44×44 以上', () {
      expect(AppSizes.tapTarget, 44);
    });

    test('カード・バッジ・見出し・上部のバー・ステップ表示の値', () {
      expect(AppSizes.cardRadius, 16);
      expect(AppSizes.badgeRadius, 8);
      expect(AppSizes.badgeFontSize, 12);
      expect(AppSizes.requiredMarkFontSize, 11);
      expect(AppSizes.requiredMarkRadius, 6);
      expect(AppSizes.sectionTitleFontSize, 18);
      expect(AppSizes.sectionLinkFontSize, 13);
      expect(AppSizes.topBarTitleFontSize, 17);
      expect(AppSizes.stepCircleSize, 28);
      expect(AppSizes.stepLabelFontSize, 12);
    });

    test('予約の流れ（BookMenu・BookDate・BookConfirm・BookDone）の値', () {
      // 本文・見出し・下の欄
      expect(
        AppSizes.bookingBodyPadding,
        const EdgeInsets.fromLTRB(16, 8, 16, 32),
      );
      expect(AppSizes.bookingHeadingFontSize, 20);
      expect(AppSizes.bookingActionBarPadding.top, 14);
      expect(AppSizes.bookingActionBarPadding.horizontal, 32);
      expect(AppSizes.bookingActionBarGap, 10);
      expect(AppSizes.bookingActionBarFontSize, 14);
      expect(AppSizes.bookingActionBarValueFontSize, 16);
      expect(AppSizes.bookingMenuGap, 16);
      // メニュー選択のカード
      expect(AppSizes.menuOptionGap, 10);
      expect(AppSizes.menuOptionPadding, 14);
      expect(AppSizes.menuOptionContentGap, 14);
      expect(AppSizes.menuOptionSelectedBorderWidth, 2);
      expect(AppSizes.menuOptionImageSize, 72);
      expect(AppSizes.menuOptionImageRadius, 12);
      expect(AppSizes.menuOptionNameFontSize, 16);
      expect(AppSizes.menuOptionSummaryFontSize, 14);
      expect(AppSizes.radioSize, 24);
      expect(AppSizes.radioDotSize, 12);
      // 日時選択
      expect(AppSizes.bookingDateGap, 14);
      expect(
        AppSizes.selectedMenuPadding,
        const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      );
      expect(AppSizes.selectedMenuRadius, 12);
      expect(AppSizes.weekButtonRadius, 12);
      expect(AppSizes.weekRangeFontSize, 16);
      expect(AppSizes.legendFontSize, 12);
      expect(AppSizes.legendGap, 16);
      expect(AppSizes.weekTablePadding, const EdgeInsets.fromLTRB(4, 6, 4, 4));
      expect(AppSizes.weekTableTimeColumnWidth, 44);
      expect(AppSizes.weekTableHeaderHeight, 48);
      expect(AppSizes.weekTableRowHeight, 44);
      expect(AppSizes.weekTableCellRadius, 10);
      expect(AppSizes.weekTableAvailableMarkFontSize, 18);
      expect(AppSizes.weekTableUnavailableMarkFontSize, 16);
      expect(AppSizes.weekTableClosedMarkFontSize, 12);
      // 予約の内容
      expect(
        AppSizes.summaryCardPadding,
        const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      );
      expect(AppSizes.summaryRowVerticalPadding, 12);
      expect(AppSizes.summaryRowGap, 12);
      expect(AppSizes.summaryLabelFontSize, 12);
      expect(AppSizes.summaryValueFontSize, 15);
      expect(AppSizes.bookingConfirmGap, 18);
      // 予約完了
      expect(AppSizes.bookingDoneGap, 18);
      expect(AppSizes.bookingDoneOuterCircleSize, 96);
      expect(AppSizes.bookingDoneInnerCircleSize, 68);
      expect(AppSizes.bookingDoneCheckIconSize, 38);
      expect(AppSizes.bookingDoneTitleFontSize, 24);
      expect(AppSizes.bookingDoneMessageFontSize, 14);
    });
  });

  group('フォント', () {
    test('見出しは Zen Maru Gothic、本文は Noto Sans JP', () {
      final theme = AppTheme.light();

      expect(theme.textTheme.bodyMedium?.fontFamily, AppFonts.body);
      expect(theme.textTheme.titleLarge?.fontFamily, AppFonts.heading);
      expect(AppFonts.body, 'NotoSansJP');
      expect(AppFonts.heading, 'ZenMaruGothic');
    });
  });
}
