import 'package:flutter/material.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 画面下部の通知（SnackBar、画面に共通の決まり 4）。
///
/// 前の通知が出ていれば消してから出す。[error] のときはエラーの色にする
/// （「キャンセルしました」「保存しました」のほかは、すべてエラーの色）。
void showAppSnackBar(
  BuildContext context,
  String message, {
  required bool error,
}) => showAppSnackBarOn(
  ScaffoldMessenger.of(context),
  message,
  errorColor: error ? Theme.of(context).colorScheme.error : null,
);

/// [messenger] に画面下部の通知を出す。画面を移る前に [ScaffoldMessenger] を
/// 取り出しておき、移ったあとに出すときに使う。[errorColor] を渡すとその色で出す。
void showAppSnackBarOn(
  ScaffoldMessengerState messenger,
  String message, {
  Color? errorColor,
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), backgroundColor: errorColor),
    );
}

/// 書き込みの失敗・15 秒のタイムアウトのとき、画面を移動せずに出す
/// 「保存できませんでした。通信状況を確認して、もう一度お試しください」（要件 59・61）。
///
/// 予約の確定・キャンセル・設定の保存で共通に使う。
void showSaveFailedSnackBar(BuildContext context) => showAppSnackBar(
  context,
  AppLocalizations.of(context).saveFailed,
  error: true,
);
