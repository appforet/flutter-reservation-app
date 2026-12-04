import 'package:flutter/material.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// ログアウトの確認（[LogoutDialog]）を出し、「ログアウト」を選んだときだけ [logout]
/// （`AuthService.logout`）を呼ぶ（#87 要件 32、L17。前は匿名アカウントのときだけ
/// 出していた）。ログアウトしたあとの画面の移動は、行き先の振り分けに任せる。
///
/// [context] は、ダイアログを出せる（[Navigator] の下にある）ものを渡す。[anonymous] は
/// 本文を匿名のアカウント向けにするか（`AuthService.isAnonymousOrUnknown`）。
Future<void> confirmAndLogout(
  BuildContext context, {
  required bool anonymous,
  required Future<void> Function() logout,
}) async {
  final confirmed = await showAppDialog(
    context,
    builder: (context) => LogoutDialog(anonymous: anonymous),
  );
  if (!confirmed) return;
  await logout();
}

/// ログアウトの確認（D-07）。ログアウトのアイコン、題名「ログアウトしますか？」、
/// ボタン「ログアウト」「戻る」。ログアウトするなら `true` で閉じる。
///
/// 本文は、メールアドレスでログインしている人（スタッフを含む）には「次回はメール
/// アドレスとパスワードでログインします。」、匿名のアカウント（[anonymous]）には
/// 「ログアウトすると、このデモで入れた予約は見られなくなります」。
///
/// デザイン案: docs/2-basic-design/design/DialogsUser.dc.html（D-07）
class LogoutDialog extends StatelessWidget {
  const LogoutDialog({required this.anonymous, super.key});

  /// 匿名のアカウント（または匿名かどうか分からない）か。
  final bool anonymous;

  static const confirmKey = Key('logout.confirm');
  static const cancelKey = Key('logout.cancel');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppDialog(
      icon: AppIconGlyph.logout,
      title: l10n.logoutConfirmTitle,
      message: anonymous
          ? l10n.logoutAnonymousConfirm
          : l10n.logoutEmailConfirm,
      confirmLabel: l10n.logout,
      cancelLabel: l10n.back,
      confirmKey: confirmKey,
      cancelKey: cancelKey,
    );
  }
}
