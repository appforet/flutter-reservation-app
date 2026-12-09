import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/app_theme.dart';

void main() {
  // AppColors の 21 色を、出どころごとに確かめる（森グリーンの 12 色、あとから足した
  // danger・dangerSoft、アプリで足した accentText・hint、デザイン案に直接の値で書かれていた
  // toastIcon・scrim・dialogShadow・saturday・sunday の 5 色）。
  group('色（デザイン案の配色「森グリーン」）', () {
    test('配色「森グリーン」の 12 色がデザイン案の値と同じ', () {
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

    test('ダイアログとトーストの危険な操作・失敗の色が、デザイン案（DialogsUser・SheetsToasts）の値と同じ', () {
      expect(AppColors.danger, const Color(0xFFB23A2E));
      expect(AppColors.dangerSoft, const Color(0xFFF8E3E0));
      expect(AppColors.toastIcon, const Color(0xFF9FD8B4));
    });

    test('ダイアログの後ろの幕と影の色が、デザイン案（DialogsUser）の値と同じ', () {
      expect(AppColors.scrim, const Color(0x8C19201C));
      expect(AppColors.dialogShadow, const Color(0x40000000));
    });

    test('accentSoft の上の文字の色（デザイン案にない色）', () {
      expect(AppColors.accentText, const Color(0xFFA8422B));
    });

    test('入力欄のプレースホルダーの色（デザイン案にない色）', () {
      expect(AppColors.hint, const Color(0xFF6B766F));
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
        ('入力欄のプレースホルダー（白の地）', AppColors.hint, AppColors.surface),
        ('主ボタン', AppColors.onp, AppColors.primary),
        ('リンク・料金', AppColors.pd, AppColors.surface),
        ('「予約確定」の札', AppColors.pd, AppColors.soft),
        ('必須の印・「初回」の札', AppColors.accentText, AppColors.accentSoft),
        ('受け付けていないますの「-」', AppColors.sub, AppColors.line),
        ('エラーの文字（白の地）', AppColors.accent, AppColors.surface),
        ('危険なボタン・失敗の通知（danger の地の白の文字）', AppColors.onp, AppColors.danger),
        (
          '危険な操作のアイコンの丸（dangerSoft の地の danger）',
          AppColors.danger,
          AppColors.dangerSoft,
        ),
        ('成功・お知らせの通知（ink の地の surface の文字）', AppColors.surface, AppColors.ink),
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
      expect(theme.inputDecorationTheme.hintStyle?.color, AppColors.hint);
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
      // 見出し・下の欄（本文の余白は AppSizes.pagePadding）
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
      expect(AppSizes.bookingConfirmGap, 18);
      // 予約完了
      expect(AppSizes.bookingDoneGap, 18);
      expect(AppSizes.bookingDoneOuterCircleSize, 96);
      expect(AppSizes.bookingDoneInnerCircleSize, 68);
      expect(AppSizes.bookingDoneCheckIconSize, 38);
      expect(AppSizes.bookingDoneTitleFontSize, 24);
      expect(AppSizes.bookingDoneMessageFontSize, 14);
    });

    test('「アイコン・名前・値」の行（予約の内容・予約詳細・お店の情報）の値', () {
      // 枠 `padding:4px 16px`、行 `padding:12px 0;gap:12px`、名前と値 `gap:2px`、
      // アイコン 20、12px / 15px・line-height 1.6
      expect(
        AppSizes.infoCardPadding,
        const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      );
      expect(AppSizes.infoRowPadding, const EdgeInsets.symmetric(vertical: 12));
      expect(AppSizes.infoRowGap, 12);
      expect(AppSizes.infoLabelGap, 2);
      expect(AppSizes.infoIconSize, 20);
      expect(AppSizes.infoLabelFontSize, 12);
      expect(AppSizes.infoValueFontSize, 15);
      expect(AppSizes.infoValueLineHeight, 1.6);
    });

    test('画面の本文・ログインと新規登録の見出し・入力欄の並びの値', () {
      expect(AppSizes.pagePadding, const EdgeInsets.fromLTRB(16, 8, 16, 32));
      expect(AppSizes.topBarHeight, 60);
      expect(AppSizes.pageTitleFontSize, 26);
      expect(AppSizes.pageTitleGap, 8);
      expect(AppSizes.leadFontSize, 14);
      expect(AppSizes.leadLineHeight, 1.7);
      expect(AppSizes.formGap, 18);
      expect(AppSizes.loginSectionGap, 26);
      expect(AppSizes.signupSectionGap, 22);
      expect(AppSizes.buttonGap, 10);
      expect(AppSizes.buttonProgressStrokeWidth, 2);
      expect(AppSizes.dividerLabelFontSize, 13);
      expect(AppSizes.dividerLabelGap, 12);
      expect(AppSizes.inlineLinkFontSize, 14);
      expect(AppSizes.inlineLinkGap, 4);
      expect(AppSizes.inputIconSize, 22);
    });

    test('上部のバーの「管理者」の印と、欄の見出し・行のカードの値', () {
      expect(AppSizes.topBarBadgeFontSize, 11);
      expect(AppSizes.topBarBadgeRadius, 6);
      expect(
        AppSizes.topBarBadgePadding,
        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      );
      expect(AppSizes.topBarBadgeGap, 8);
      expect(AppSizes.groupLabelFontSize, 13);
      expect(AppSizes.groupGap, 8);
      expect(AppSizes.groupSpacing, 24);
      expect(AppSizes.listRowMinHeight, 56);
      expect(
        AppSizes.listRowPadding,
        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      );
      expect(AppSizes.listDividerIndent, 16);
    });

    test('営業時間・予約枠の値', () {
      expect(AppSizes.scheduleWeekdayWidth, 44);
      expect(AppSizes.scheduleTimeRadius, 10);
      expect(AppSizes.scheduleTimeFontSize, 14);
      expect(AppSizes.scheduleTimeMenuMaxHeight, 320);
      expect(AppSizes.scheduleCapacityRowMinHeight, 60);
      expect(AppSizes.stepperButtonRadius, 12);
      expect(AppSizes.stepperValueWidth, 40);
      expect(AppSizes.stepperValueFontSize, 17);
      expect(
        AppSizes.closedDayRowPadding,
        const EdgeInsets.fromLTRB(16, 10, 8, 10),
      );
    });

    test('メニュー管理・メニュー登録の値（AdminMenu・AdminMenuEdit）', () {
      expect(AppSizes.pagePadding, const EdgeInsets.fromLTRB(16, 8, 16, 32));
      expect(AppSizes.formGap, 18);
      expect(AppSizes.menuListGap, 14);
      expect(AppSizes.menuRowGap, 10);
      expect(AppSizes.menuThumbnailSize, 56);
      expect(AppSizes.menuThumbnailRadius, 10);
      expect(AppSizes.menuRowNameFontSize, 15);
      expect(AppSizes.menuRowDetailFontSize, 12);
      expect(AppSizes.menuEditSectionGap, 20);
      expect(AppSizes.segmentedPadding, 4);
      expect(AppSizes.segmentedRadius, 12);
      expect(AppSizes.segmentRadius, 10);
      expect(AppSizes.segmentFontSize, 14);
      expect(AppSizes.textButtonGap, 6);
      expect(AppSizes.textButtonHeight, 48);
      expect(AppSizes.textButtonFontSize, 15);
      expect(AppSizes.inputSuffixFontSize, 15);
      expect(AppSizes.imageUploadHeight, 180);
      expect(AppSizes.imageUploadRadius, 16);
      expect(AppSizes.imageUploadBorderWidth, 2);
      expect(AppSizes.imageUploadGap, 8);
      expect(AppSizes.imageUploadIconSize, 30);
      expect(AppSizes.imageUploadLabelFontSize, 14);
      expect(AppSizes.imageUploadNoteFontSize, 12);
      expect(AppSizes.placeholderIconSize, 20);
      expect(AppSizes.placeholderLabelFontSize, 10);
      expect(AppSizes.placeholderLargeIconSize, 26);
      expect(AppSizes.placeholderLargeLabelFontSize, 12);
      expect(AppSizes.placeholderGap, 6);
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

    test('Android でも、テーマの文字の様式は同梱の Roboto（Web のエンジン用）にならない', () {
      // Android の Material の文字の様式の既定は Roboto。同梱の Roboto（太さは 400 だけ、#234）は
      // OS の Roboto より優先されるので、テーマの様式が Roboto のままだと、太字が OS のものと変わる。
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final theme = AppTheme.light();

      for (final textTheme in [theme.textTheme, theme.primaryTextTheme]) {
        for (final style in [
          textTheme.displayLarge,
          textTheme.displayMedium,
          textTheme.displaySmall,
          textTheme.headlineLarge,
          textTheme.headlineMedium,
          textTheme.headlineSmall,
          textTheme.titleLarge,
          textTheme.titleMedium,
          textTheme.titleSmall,
          textTheme.bodyLarge,
          textTheme.bodyMedium,
          textTheme.bodySmall,
          textTheme.labelLarge,
          textTheme.labelMedium,
          textTheme.labelSmall,
        ]) {
          expect(
            style?.fontFamily,
            anyOf(AppFonts.body, AppFonts.heading),
            reason: '${style?.debugLabel}',
          );
        }
      }
    });
  });
}
