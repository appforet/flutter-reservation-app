import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 書き込みの結果の、画面下部の表示の Key（文言の変更で壊れないもの）。
abstract final class WriteFeedbackKeys {
  static const succeeded = Key('writeFeedback.succeeded');
  static const failed = Key('writeFeedback.failed');
}

/// 書き込みの成功を、画面下部に成功の通知（ink の地とチェック）で出す（要件 62・33、
/// 画面に共通の決まり 4）。画面は移動しない。
void showWriteSucceeded(BuildContext context, String message) {
  showAppSnackBarOn(
    ScaffoldMessenger.of(context),
    message,
    kind: AppToastKind.success,
    messageKey: WriteFeedbackKeys.succeeded,
  );
}

/// 書き込みの失敗の共通の表示（要件 59）。画面を移動せず、画面下部に失敗の通知で
/// 「保存できませんでした。…」（[message] を渡せばその文）を出す。入力した内容は、
/// 呼び出し元の画面がそのまま持つ。
void showWriteFailed(BuildContext context, {String? message}) {
  final l10n = AppLocalizations.of(context);
  showAppSnackBarOn(
    ScaffoldMessenger.of(context),
    message ?? l10n.saveFailed,
    kind: AppToastKind.error,
    messageKey: WriteFeedbackKeys.failed,
  );
}

/// 書き込みの失敗 [error] を、種類ごとの画面の動きにする（技術的な決定 52）。
///
/// - 認証の失効: ログインの有効期限切れのダイアログ（[SessionExpiredDialog]）を出し、
///   閉じてから [signOut] でログアウトして、ログイン画面に移す（要件 63、#87 要件 36。
///   移動は行き先の振り分けに任せる）。返す Future は、ダイアログを閉じてログアウトが
///   終わってから完了する
/// - それ以外: [showWriteFailed]（文は [failedMessage]。`null` なら「保存できませんでした。…」）
///
/// `lib/core/` は機能を参照しない（技術的な決定 24）ので、ログアウトの処理
/// （`auth` のサービスの `signOutAfterSessionExpired`）は呼び出し元の画面から受け取る。
///
/// 枠の競合（要件 31）は、予約の確定の画面が先に受け持つ。ここに届いたときは
/// 書き込みの失敗として出す。
///
/// まだ ViewModel の形に作り直していない画面のためのもの（#202 要件 9）。作り直した
/// 画面は、[showWriteFailure] を使う。
Future<void> handleWriteFailure(
  BuildContext context,
  WidgetRef ref,
  Object error, {
  required Future<void> Function() signOut,
  String? failedMessage,
}) => WriteFailureHandler.of(
  context,
  ref,
  signOut: signOut,
  failedMessage: failedMessage,
)(error);

/// [handleWriteFailure] と同じことを、`WidgetRef` を受け取らずに行う（#202 要件 9）。
///
/// [signOut] は、画面の ViewModel の、認証の失効のあとのログアウトの操作。ログアウトの
/// 失敗の記録は、[signOut] の側で行う（ここでは記録しない）。
Future<void> showWriteFailure(
  BuildContext context,
  Object error, {
  required Future<void> Function() signOut,
  String? failedMessage,
}) => WriteFailureHandler(
  context,
  signOut: signOut,
  failedMessage: failedMessage,
)(error);

/// [handleWriteFailure] を、書き込みの前に必要なもの（通知とダイアログの出し先・文・
/// 記録）を取り出しておいて行うもの。書き込みの間に画面を離れても、失敗を知らせ、
/// 認証の失効ならダイアログを出してログアウトできる（#99、#87 要件 36）。
final class WriteFailureHandler {
  /// [context] から、失敗の表示に要るものを今のうちに取り出す（`WidgetRef` を
  /// 受け取らない形。#202 要件 9）。
  ///
  /// [signOut] は、画面の ViewModel の、認証の失効のあとのログアウトの操作。
  /// ログアウトの失敗の記録は、[signOut] の側で行う（ここでは記録しない）。
  WriteFailureHandler(
    BuildContext context, {
    required Future<void> Function() signOut,
    String? failedMessage,
  }) : this._(context, signOut: signOut, failedMessage: failedMessage);

  /// [context] と [ref] から、失敗の表示に要るものを今のうちに取り出す。
  ///
  /// まだ ViewModel の形に作り直していない画面のためのもの（#202 要件 9）。
  WriteFailureHandler.of(
    BuildContext context,
    WidgetRef ref, {
    required Future<void> Function() signOut,
    String? failedMessage,
  }) : this._(
         context,
         signOut: signOut,
         failedMessage: failedMessage,
         logger: ref.read(appLoggerProvider),
       );

  WriteFailureHandler._(
    BuildContext context, {
    required Future<void> Function() signOut,
    String? failedMessage,
    AppLogger? logger,
  }) : _messenger = ScaffoldMessenger.of(context),
       // 画面を離れても出せるよう、ダイアログはアプリの一番上の Navigator に出す。
       _navigator = Navigator.of(context, rootNavigator: true),
       _message = failedMessage ?? AppLocalizations.of(context).saveFailed,
       _logger = logger,
       _signOut = signOut;

  final ScaffoldMessengerState _messenger;
  final NavigatorState _navigator;
  final String _message;

  /// ログアウトの失敗を記録する先。`null` なら記録しない（受け取ったログアウトの処理の側で記録する）。
  final AppLogger? _logger;
  final Future<void> Function() _signOut;

  /// 出している最中の D-11 とログアウト（アプリの Navigator ごとに 1 つ）。結果は
  /// ログアウトできたか。
  static final _expiring = Expando<Future<bool>>(
    'WriteFailureHandler._expiring',
  );

  /// 失敗 [error] を、種類ごとの画面の動きにする（[handleWriteFailure]）。
  ///
  /// 認証の失効が 2 つの書き込みで同時に分かったときは、ダイアログを重ねず、
  /// ログアウトも 1 回だけにする。あとから分かったものは、先のものが終わるのを待つ。
  Future<void> call(Object error) async {
    if (error is! WriteSessionExpiredException) {
      _showFailed();
      return;
    }
    var expiring = _expiring[_navigator];
    if (expiring == null) {
      expiring = _expire();
      _expiring[_navigator] = expiring;
      unawaited(expiring.whenComplete(() => _expiring[_navigator] = null));
    }
    if (!await expiring) {
      // ログイン画面に戻せなかったので、少なくとも保存できなかったことは知らせる。
      _showFailed();
    }
  }

  /// D-11 を出し、閉じたらログアウトする。ログアウトできたら `true`。
  Future<bool> _expire() async {
    // ボタンでも端末の戻るでも、閉じたらログアウトする（外を押しても閉じない）。
    // 出し先がもうないときは、すぐログアウトする。
    if (_navigator.mounted) {
      await showAppDialog(
        _navigator.context,
        barrierDismissible: false,
        builder: (_) => const SessionExpiredDialog(),
      );
    }
    try {
      await _signOut();
      return true;
    } on Object catch (signOutError, stackTrace) {
      _logger?.error(
        '認証の失効のあと、ログアウトできませんでした',
        error: signOutError,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  void _showFailed() {
    if (!_messenger.mounted) return;
    showAppSnackBarOn(
      _messenger,
      _message,
      kind: AppToastKind.error,
      messageKey: WriteFeedbackKeys.failed,
    );
  }
}

/// ログインの有効期限切れ（D-11）。鍵のアイコン、題名「もう一度ログインしてください」、
/// 本文「ログインの情報が無効になりました。…」、ボタン「ログイン画面へ」の 1 つ。
///
/// 出すのは [WriteFailureHandler] だけ（書き込みで認証の失効が分かったとき）。
/// アプリを開いたときや役割を読むときの失効では出さない（#87 要件 36）。
///
/// デザイン案: docs/2-basic-design/design/DialogsUser.dc.html（D-11）。本文はデザイン案のものを
/// 使わない（Firebase Authentication のログインは決まった時間では切れないため）。
class SessionExpiredDialog extends StatelessWidget {
  const SessionExpiredDialog({super.key});

  static const confirmKey = Key('sessionExpired.toLogin');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppDialog(
      icon: AppIconGlyph.lock,
      title: l10n.sessionExpiredTitle,
      message: l10n.sessionExpiredMessage,
      confirmLabel: l10n.sessionExpiredToLogin,
      confirmKey: confirmKey,
    );
  }
}
