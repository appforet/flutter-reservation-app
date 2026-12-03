import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// ログアウトする。マイページ・管理者のホームと、役割の読み込みに失敗した画面から使う。
///
/// 先に確認（[LogoutDialog]）を出し、「ログアウト」を選んだときだけログアウトする
/// （#87 要件 32、L17。前は匿名アカウントのときだけ出していた）。ログアウトしたあとの
/// 画面の移動は、行き先の振り分けに任せる。[context] は、ダイアログを出せる
/// （[Navigator] の下にある）ものを渡す。
Future<void> logout(BuildContext context, WidgetRef ref) async {
  // ダイアログやログアウトを待つ間に呼び出し元の画面がなくなることがあるので、
  // 使うものは先に取り出しておく。
  final container = ProviderScope.containerOf(context, listen: false);
  final repository = ref.read(authRepositoryProvider);
  final logger = ref.read(appLoggerProvider);
  // 匿名アカウントは、ログアウトすると二度とログインできない（要件 10）ので、本文で
  // 知らせる。ログイン状態を戻している途中などで匿名かどうか分からないときも同じ本文。
  final anonymous = repository.currentUser?.isAnonymous ?? true;
  final confirmed = await showAppDialog(
    context,
    builder: (context) => LogoutDialog(anonymous: anonymous),
  );
  if (!confirmed) return;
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
