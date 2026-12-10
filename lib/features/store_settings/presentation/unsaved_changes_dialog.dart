import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 保存していない変更の確認（A-07）で選んだもの。
enum UnsavedChangesChoice {
  /// 「保存する」: 保存してから移る。
  save,

  /// 「保存せずに移動」: 変更を捨てて移る。
  discard,

  /// 「キャンセル」: 画面にとどまる（ダイアログの外を押したとき・端末の戻るも同じ）。
  cancel,
}

/// 保存していない変更の確認（A-07）を出す（#281 要件 16・17）。
///
/// [canSave] が `false`（営業時間の形が合わない・読めていない部分がある）なら、
/// 「保存する」を押せなくする。ダイアログの外を押したとき・端末の戻るで閉じたときは
/// [UnsavedChangesChoice.cancel]（変更を捨てない）。
Future<UnsavedChangesChoice> showUnsavedChangesDialog(
  BuildContext context, {
  required bool canSave,
}) async =>
    await showDialog<UnsavedChangesChoice>(
      context: context,
      barrierColor: AppColors.scrim,
      builder: (_) => UnsavedChangesDialog(canSave: canSave),
    ) ??
    UnsavedChangesChoice.cancel;

/// 未保存の変更（A-07）。鉛筆のアイコン、題名「変更が保存されていません」、本文
/// 「保存してから移動しますか？」、ボタンは上から「保存する」（主ボタン）「保存せずに
/// 移動」（枠線）「キャンセル」（文字だけ）。営業時間・予約枠の画面だけで使う
/// （プロフィール編集は D-09 の `DiscardChangesDialog`）。
///
/// デザイン案: docs/2-basic-design/design/DialogsAdmin.dc.html（A-07）
class UnsavedChangesDialog extends StatelessWidget {
  const UnsavedChangesDialog({required this.canSave, super.key});

  /// 「保存する」を押せるか。
  final bool canSave;

  static const dialogKey = Key('unsavedChanges.dialog');
  static const saveKey = Key('unsavedChanges.save');
  static const discardKey = Key('unsavedChanges.discard');
  static const cancelKey = Key('unsavedChanges.cancel');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    void close(UnsavedChangesChoice choice) =>
        Navigator.of(context).pop(choice);
    return AppDialog.withButtons(
      key: dialogKey,
      tone: AppDialogTone.unsaved,
      icon: AppIconGlyph.pencil,
      title: l10n.unsavedChangesTitle,
      message: l10n.unsavedChangesMessage,
      buttons: [
        AppPrimaryButton(
          key: saveKey,
          label: l10n.saveButton,
          onPressed: canSave ? () => close(UnsavedChangesChoice.save) : null,
        ),
        AppOutlinedButton(
          key: discardKey,
          label: l10n.unsavedChangesDiscard,
          tone: AppOutlinedButtonTone.neutral,
          onPressed: () => close(UnsavedChangesChoice.discard),
        ),
        _CancelButton(
          key: cancelKey,
          label: l10n.unsavedChangesCancel,
          onPressed: () => close(UnsavedChangesChoice.cancel),
        ),
      ],
    );
  }
}

/// 「キャンセル」（地も枠線もない、sub の文字のボタン）。横幅いっぱいで、高さは
/// 枠線のボタンと同じ最小の高さ（文字を大きくすると折り返して伸びる）。
///
/// デザイン案: `min-height:50px;background:transparent;color:sub;border:0`
class _CancelButton extends StatelessWidget {
  const _CancelButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.sub,
          minimumSize: const Size(
            AppSizes.tapTarget,
            AppSizes.outlinedButtonHeight,
          ),
          padding: AppSizes.buttonPadding,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(AppSizes.buttonRadius),
            ),
          ),
          textStyle: const TextStyle(
            fontFamily: AppFonts.body,
            fontSize: AppSizes.neutralButtonFontSize,
            fontWeight: FontWeight.w500,
          ),
        ),
        onPressed: onPressed,
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}
