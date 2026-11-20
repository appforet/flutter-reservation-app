import 'package:flutter/material.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// キャンセルの確認を出す（要件 36）。スタッフの予約一覧（要件 46）でも同じものを使う。
///
/// 「キャンセルする」なら `true`、「戻る」やダイアログの外を押して閉じたときは `false` を返す。
Future<bool> showCancelReservationDialog(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => const CancelReservationDialog(),
    ) ??
    false;

/// キャンセルの確認。本文は「この予約をキャンセルしますか？」、選択肢は「戻る」
/// 「キャンセルする」（構成案の「状態・ダイアログ・通知」の「キャンセルの確認」）。
/// 「キャンセルする」の文字はエラーの色にする（画面に共通の決まり 5）。
class CancelReservationDialog extends StatelessWidget {
  const CancelReservationDialog({super.key});

  static const backKey = Key('cancelReservation.back');
  static const confirmKey = Key('cancelReservation.confirm');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      content: Text(l10n.cancelConfirm),
      actions: [
        TextButton(
          key: backKey,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.back),
        ),
        TextButton(
          key: confirmKey,
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(
            l10n.cancelConfirmAction,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
