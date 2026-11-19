import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/domain/auth_repository.dart';
import 'package:reservation_app/features/auth/presentation/app_session_provider.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// ログアウトする。右上のメニューと、役割の読み込みに失敗した画面から使う。
///
/// 匿名アカウントのときは、先に確認を出す（要件 10）。ログアウトしたあとの
/// 画面の移動は、行き先の振り分けに任せる。[context] は、ダイアログを出せる
/// （[Navigator] の下にある）ものを渡す。
Future<void> logout(BuildContext context, WidgetRef ref) async {
  // ダイアログやログアウトを待つ間に呼び出し元の画面がなくなることがあるので、
  // 使うものは先に取り出しておく。
  final container = ProviderScope.containerOf(context, listen: false);
  final repository = ref.read(authRepositoryProvider);
  final logger = ref.read(appLoggerProvider);
  // 匿名アカウントは、ログアウトすると二度とログインできない（要件 10）。
  // ログイン状態を戻している途中などで匿名かどうか分からないときも、念のため確認する。
  if (repository.currentUser?.isAnonymous ?? true) {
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
    return;
  }
  // ログイン状態の購読が失敗して終わっていると、ログアウトしたことが届かない。
  // 再試行と同じく読み直して、ログアウトの状態にする。
  if (container.read(authUserProvider).hasError) {
    container.invalidate(authUserProvider);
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
