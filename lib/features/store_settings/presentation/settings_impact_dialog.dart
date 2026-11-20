import 'package:flutter/material.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 設定の変更が予約済みの予約にかかるときの確認を出す（要件 53）。
///
/// 「保存する」なら `true`、「戻る」やダイアログの外を押して閉じたときは `false` を返す。
Future<bool> showSettingsImpactDialog(
  BuildContext context, {
  required int count,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => SettingsImpactDialog(count: count),
    ) ??
    false;

/// 設定の変更の確認。本文は「この変更の対象に予約済みの予約が ○ 件あります。…」、
/// 選択肢は「戻る」「保存する」（構成案の「状態・ダイアログ・通知」の「設定の変更の確認」）。
class SettingsImpactDialog extends StatelessWidget {
  const SettingsImpactDialog({required this.count, super.key});

  /// 変更にかかる予約済みの予約の件数。
  final int count;

  static const backKey = Key('settingsImpact.back');
  static const saveKey = Key('settingsImpact.save');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      content: Text(l10n.settingsImpactConfirm(count)),
      actions: [
        TextButton(
          key: backKey,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.back),
        ),
        TextButton(
          key: saveKey,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(
            l10n.saveButton,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
