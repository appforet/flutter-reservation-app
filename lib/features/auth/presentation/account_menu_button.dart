import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/domain/auth_repository.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 画面右上のメニュー。項目は「ログアウト」だけ（画面に共通の決まり 6）。
class AccountMenuButton extends ConsumerWidget {
  const AccountMenuButton({super.key});

  static const buttonKey = Key('accountMenu.button');
  static const logoutItemKey = Key('accountMenu.logout');
  static const confirmLogoutKey = Key('accountMenu.confirmLogout');
  static const cancelLogoutKey = Key('accountMenu.cancelLogout');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return PopupMenuButton<void>(
      key: buttonKey,
      icon: const Icon(Icons.more_vert),
      itemBuilder: (context) => [
        PopupMenuItem<void>(
          key: logoutItemKey,
          onTap: () => _logout(context, ref),
          child: Text(l10n.logout),
        ),
      ],
    );
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(authRepositoryProvider);
    final logger = ref.read(appLoggerProvider);
    if (repository.currentUser?.isAnonymous ?? false) {
      // 匿名アカウントは、ログアウトすると二度とログインできない（要件 10）。
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => const _AnonymousLogoutDialog(),
      );
      if (confirmed != true) return;
    }
    try {
      await repository.signOut();
    } on Object catch (error, stackTrace) {
      logger.error('ログアウトできませんでした', error: error, stackTrace: stackTrace);
    }
  }
}

class _AnonymousLogoutDialog extends StatelessWidget {
  const _AnonymousLogoutDialog();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      content: Text(l10n.logoutAnonymousConfirm),
      actions: [
        TextButton(
          key: AccountMenuButton.cancelLogoutKey,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.back),
        ),
        TextButton(
          key: AccountMenuButton.confirmLogoutKey,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.logout),
        ),
      ],
    );
  }
}
