import 'package:flutter/material.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 設定の画面の下部の「保存する」。処理中は押せず、進行表示を出す（要件 60）。
///
/// 画面の Scaffold の `bottomNavigationBar` に置く（まわりの余白もこの部品が持つ）。
/// 画面下部の通知は、その上に出るので、通知が出ている間も押し直せる（#53）。
///
/// 操作の対象の Key（文言の変更で壊れないもの）は、各画面が [buttonKey] と [savingKey] に渡す。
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
    // 浮いたタブバーのぶんの余白（外枠が渡す）の上に置く。
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: FilledButton(
          key: buttonKey,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: saving ? null : onPressed,
          child: saving
              ? SizedBox.square(
                  key: savingKey,
                  dimension: 20,
                  child: const CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.saveButton),
        ),
      ),
    );
  }
}
