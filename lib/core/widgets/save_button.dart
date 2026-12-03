import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 設定の画面の下部の「保存する」。処理中は押せず、進行表示を出す（要件 60）。
///
/// 画面の Scaffold の `bottomNavigationBar` に置く（まわりの余白もこの部品が持つ）。
/// 画面下部の通知は、その上に出るので、通知が出ている間も押し直せる（#53）。
///
/// 操作の対象の Key（文言の変更で壊れないもの）は、各画面が [buttonKey] と [savingKey] に渡す。
///
/// 色・角・文字は主ボタン（`AppPrimaryButton`）と同じく [AppTheme.primaryButtonStyle] で決め、
/// ここでは最小の大きさ（横幅いっぱい）だけを差し替える。処理中は、文字を出さず進行表示だけを出す。
/// デザイン案: docs/2-basic-design/design/AdminSchedule.dc.html の「保存する」
class SaveButton extends StatelessWidget {
  const SaveButton({
    required this.buttonKey,
    required this.savingKey,
    required this.saving,
    required this.onPressed,
    super.key,
  });

  /// ボタン（`FilledButton`）の Key。
  final Key buttonKey;

  /// 処理中の進行表示の Key。
  final Key savingKey;

  /// 保存の処理中か。
  final bool saving;

  /// 押したときの処理。`null` なら押せない（保存できない入力のとき）。
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // 端末の下の安全な領域の上に置く（下のタブの中では、タブが受け持つので 0）。
    return SafeArea(
      top: false,
      child: Padding(
        padding: AppSizes.saveButtonPadding,
        child: FilledButton(
          key: buttonKey,
          style: AppTheme.primaryButtonStyle.copyWith(
            minimumSize: const WidgetStatePropertyAll(
              Size.fromHeight(AppSizes.primaryButtonHeight),
            ),
          ),
          onPressed: saving ? null : onPressed,
          child: saving
              ? SizedBox.square(
                  key: savingKey,
                  dimension: AppSizes.buttonIconSize,
                  child: const CircularProgressIndicator(
                    strokeWidth: AppSizes.buttonProgressStrokeWidth,
                  ),
                )
              : Text(l10n.saveButton),
        ),
      ),
    );
  }
}
