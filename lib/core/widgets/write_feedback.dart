import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 書き込みの結果の、画面下部の表示の Key（文言の変更で壊れないもの）。
abstract final class WriteFeedbackKeys {
  static const succeeded = Key('writeFeedback.succeeded');
  static const failed = Key('writeFeedback.failed');
}

/// 書き込みの成功を、画面下部に通常の色で出す（要件 62、画面に共通の決まり 4）。
/// 画面は移動しない。
void showWriteSucceeded(BuildContext context, String message) {
  showAppSnackBarOn(
    ScaffoldMessenger.of(context),
    message,
    messageKey: WriteFeedbackKeys.succeeded,
  );
}

/// 書き込みの失敗の共通の表示（要件 59）。画面を移動せず、画面下部にエラーの色で
/// 「保存できませんでした。…」（[message] を渡せばその文）を出す。入力した内容は、
/// 呼び出し元の画面がそのまま持つ。
void showWriteFailed(BuildContext context, {String? message}) {
  final l10n = AppLocalizations.of(context);
  showAppSnackBarOn(
    ScaffoldMessenger.of(context),
    message ?? l10n.saveFailed,
    errorColor: Theme.of(context).colorScheme.error,
    messageKey: WriteFeedbackKeys.failed,
  );
}

/// 書き込みの失敗 [error] を、種類ごとの画面の動きにする（技術的な決定 52）。
///
/// - 認証の失効: [signOut] でログアウトして、ログイン画面に戻す（要件 63。移動は
///   行き先の振り分けに任せる）
/// - それ以外: [showWriteFailed]（文は [failedMessage]。`null` なら「保存できませんでした。…」）
///
/// `lib/core/` は機能を参照しない（技術的な決定 24）ので、ログアウトの処理
/// （`auth` のサービスの `signOutAfterSessionExpired`）は呼び出し元の画面から受け取る。
///
/// 枠の競合（要件 31）は、予約の確定の画面が先に受け持つ。ここに届いたときは
/// 書き込みの失敗として出す。
Future<void> handleWriteFailure(
  BuildContext context,
  WidgetRef ref,
  Object error, {
  required Future<void> Function() signOut,
  String? failedMessage,
}) async {
  if (error is! WriteSessionExpiredException) {
    showWriteFailed(context, message: failedMessage);
    return;
  }
  final logger = ref.read(appLoggerProvider);
  try {
    await signOut();
  } on Object catch (signOutError, stackTrace) {
    logger.error(
      '認証の失効のあと、ログアウトできませんでした',
      error: signOutError,
      stackTrace: stackTrace,
    );
    // ログイン画面に戻せなかったので、少なくとも保存できなかったことは知らせる。
    if (context.mounted) showWriteFailed(context, message: failedMessage);
  }
}
