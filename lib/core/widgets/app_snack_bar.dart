import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';

/// 画面下部の通知（トースト）の種類（要件 33）。
enum AppToastKind {
  /// 成功（「キャンセルしました」「保存しました」など）。ink の地とチェック（T-02・T-03）。
  success,

  /// お知らせ（「準備中です」）。ink の地とベル。
  info,

  /// 失敗。danger の地と注意のアイコン（T-07。「再試行」は置かない）。
  error,
}

/// 画面下部の通知（トースト、要件 33、画面に共通の決まり 4）。
///
/// 前の通知が出ていれば消してから出す。見た目は [kind] で決まる。
/// 書き込みの成功・失敗の共通の表示は `write_feedback.dart` にある。
///
/// 通知が出ている間は、一覧の下に通知の分の余白を足せる（`snack_bar_inset.dart`、#56）。
void showAppSnackBar(
  BuildContext context,
  String message, {
  required AppToastKind kind,
}) => showAppSnackBarOn(ScaffoldMessenger.of(context), message, kind: kind);

/// [messenger] に画面下部の通知を出す。画面を移る前に [ScaffoldMessenger] を
/// 取り出しておき、移ったあとに出すときに使う。[messageKey] は文言の Text に付ける Key。
///
/// デザイン案: docs/2-basic-design/design/SheetsToasts.dc.html の T-02・T-03・T-07
/// （`min-height:52px;padding:8px 10px 8px 16px;border-radius:14px;gap:10px`、
/// 文字は `font-size:14px;font-weight:500`）
void showAppSnackBarOn(
  ScaffoldMessengerState messenger,
  String message, {
  required AppToastKind kind,
  Key? messageKey,
}) {
  messenger.hideCurrentSnackBar();
  showSnackBarWithInset(
    messenger,
    content: AppToastContent(
      message: message,
      kind: kind,
      messageKey: messageKey,
    ),
    backgroundColor: switch (kind) {
      AppToastKind.success || AppToastKind.info => AppColors.ink,
      AppToastKind.error => AppColors.danger,
    },
  );
}

/// 通知の中身（左のアイコンと文言）。
class AppToastContent extends StatelessWidget {
  const AppToastContent({
    required this.message,
    required this.kind,
    this.messageKey,
    super.key,
  });

  final String message;
  final AppToastKind kind;

  /// 文言の Text に付ける Key（`find.byKey` で文言を探せる）。
  final Key? messageKey;

  @override
  Widget build(BuildContext context) {
    final (glyph, iconColor, textColor) = switch (kind) {
      AppToastKind.success => (
        AppIconGlyph.check,
        AppColors.toastIcon,
        AppColors.surface,
      ),
      AppToastKind.info => (
        AppIconGlyph.bell,
        AppColors.toastIcon,
        AppColors.surface,
      ),
      AppToastKind.error => (AppIconGlyph.info, AppColors.onp, AppColors.onp),
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.toastMinHeight),
      child: Padding(
        padding: AppSizes.toastPadding,
        child: Row(
          spacing: AppSizes.toastGap,
          children: [
            AppIcon(
              glyph,
              size: AppSizes.toastIconSize,
              color: iconColor,
              strokeWidth: AppSizes.toastIconStrokeWidth,
            ),
            Expanded(
              child: Text(
                message,
                key: messageKey,
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: AppSizes.toastFontSize,
                  fontWeight: FontWeight.w500,
                  height: AppSizes.toastLineHeight,
                  color: textColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// SnackBar は Hero のタグを中身の文字列から作るので、通知ごとに違う文字列に
  /// なるよう、文言を含める（`snack_bar_inset.dart`）。
  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(StringProperty('message', message))
      ..add(EnumProperty<AppToastKind>('kind', kind));
  }
}
