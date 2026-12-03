import 'package:flutter/material.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 予約の重複（D-05）を出し、閉じるまで待つ（#87 要件 35）。
///
/// ボタン・ダイアログの外・端末の戻るのどれで閉じても同じ扱い（呼び出し元は日時選択に
/// 戻す）なので、結果は返さない。
Future<void> showSlotConflictDialog(BuildContext context) => showAppDialog(
  context,
  builder: (_) => const SlotConflictDialog(),
);

/// 予約の重複（D-05）。注意のアイコン（dangerSoft の丸）、題名「この時間は先に予約が
/// 入りました」、本文「申し訳ありません。別の日時をお選びください。」、ボタン
/// 「日時を選び直す」の 1 つ。
///
/// デザイン案: docs/2-basic-design/design/DialogsUser.dc.html（D-05）
class SlotConflictDialog extends StatelessWidget {
  const SlotConflictDialog({super.key});

  static const confirmKey = Key('slotConflict.reselect');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppDialog(
      tone: AppDialogTone.caution,
      icon: AppIconGlyph.info,
      title: l10n.slotConflictTitle,
      message: l10n.slotConflictMessage,
      confirmLabel: l10n.slotConflictReselect,
      confirmKey: confirmKey,
    );
  }
}
