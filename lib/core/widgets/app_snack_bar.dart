import 'package:flutter/material.dart';

/// 画面下部の通知（SnackBar、画面に共通の決まり 4）。
///
/// 前の通知が出ていれば消してから出す。[error] のときはエラーの色にする
/// （「キャンセルしました」「保存しました」のほかは、すべてエラーの色）。
/// 書き込みの成功・失敗の共通の表示は `write_feedback.dart` にある。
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
