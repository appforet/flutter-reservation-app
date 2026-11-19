import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 画面右上のメニュー。項目は「ログアウト」だけ（画面に共通の決まり 6）。
class AccountMenuButton extends ConsumerWidget {
  const AccountMenuButton({super.key});

  static const buttonKey = Key('accountMenu.button');
  static const logoutItemKey = Key('accountMenu.logout');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return PopupMenuButton<void>(
      key: buttonKey,
      icon: const Icon(Icons.more_vert),
      itemBuilder: (context) => [
        PopupMenuItem<void>(
          key: logoutItemKey,
          onTap: () => logout(context, ref),
          child: Text(l10n.logout),
        ),
      ],
    );
  }
}
