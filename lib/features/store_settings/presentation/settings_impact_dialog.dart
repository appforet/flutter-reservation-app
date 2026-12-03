import 'package:flutter/material.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 設定の変更が予約済みの予約にかかるときの確認を出す（要件 53）。
///
/// 「このまま保存する」なら `true`、「戻る」やダイアログの外を押して閉じたときは
/// `false` を返す。
Future<bool> showSettingsImpactDialog(
  BuildContext context, {
  required int count,
}) => showAppDialog(
  context,
  builder: (context) => SettingsImpactDialog(count: count),
);

/// 設定の変更の確認（A-04）。カレンダーのアイコン、題名「この変更の対象に予約が
/// ○ 件あります」、本文「予約は自動ではキャンセルされません。…」、ボタン
/// 「このまま保存する」（danger）「戻る」。
///
/// デザイン案の予約の一覧と「予約を確認する」は置かない（ダイアログには件数しか
/// 渡していないため。仕様書 #87 の後続の Spec 5）。
///
/// デザイン案: docs/2-basic-design/design/DialogsAdmin.dc.html（A-04）
class SettingsImpactDialog extends StatelessWidget {
  const SettingsImpactDialog({required this.count, super.key});

  /// 変更にかかる予約済みの予約の件数。
  final int count;

  static const backKey = Key('settingsImpact.back');
  static const saveKey = Key('settingsImpact.save');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppDialog(
      tone: AppDialogTone.danger,
      icon: AppIconGlyph.calendar,
      title: l10n.settingsImpactConfirm(count),
      message: l10n.settingsImpactConfirmNote,
      confirmLabel: l10n.settingsImpactSave,
      cancelLabel: l10n.back,
      confirmKey: saveKey,
      cancelKey: backKey,
    );
  }
}
