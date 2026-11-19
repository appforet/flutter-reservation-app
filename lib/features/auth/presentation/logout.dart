import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/domain/auth_repository.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// ログアウトする。右上のメニューと、役割の読み込みに失敗した画面から使う。
///
/// 匿名アカウントのときは、先に確認を出す（要件 10）。ログアウトしたあとの
/// 画面の移動は、行き先の振り分けに任せる。[context] は、ダイアログを出せる
/// （[Navigator] の下にある）ものを渡す。
Future<void> logout(BuildContext context, WidgetRef ref) async {
  final repository = ref.read(authRepositoryProvider);
  final logger = ref.read(appLoggerProvider);
  if (repository.currentUser?.isAnonymous ?? false) {
    // 匿名アカウントは、ログアウトすると二度とログインできない（要件 10）。
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => const AnonymousLogoutDialog(),
    );
    if (confirmed != true) return;
  }
  try {
    await repository.signOut();
  } on Object catch (error, stackTrace) {
    logger.error('ログアウトできませんでした', error: error, stackTrace: stackTrace);
  }
}

/// 匿名アカウントのログアウトの確認。ログアウトするなら `true` を返す。
class AnonymousLogoutDialog extends StatelessWidget {
  const AnonymousLogoutDialog({super.key});

  static const confirmKey = Key('logout.confirm');
  static const cancelKey = Key('logout.cancel');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      content: Text(l10n.logoutAnonymousConfirm),
      actions: [
        TextButton(
          key: cancelKey,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.back),
        ),
        TextButton(
          key: confirmKey,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.logout),
        ),
      ],
    );
  }
}
