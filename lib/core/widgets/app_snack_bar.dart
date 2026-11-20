import 'package:flutter/material.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';

/// 画面下部の通知（SnackBar、画面に共通の決まり 4）。
///
/// 前の通知が出ていれば消してから出す。[error] のときはエラーの色にする
/// （「キャンセルしました」「保存しました」のほかは、すべてエラーの色）。
/// 書き込みの成功・失敗の共通の表示は `write_feedback.dart` にある。
///
/// 通知が出ている間は、一覧の下に通知の分の余白を足せる（`snack_bar_inset.dart`、#56）。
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
/// [messageKey] は文言の Text に付ける Key。
void showAppSnackBarOn(
  ScaffoldMessengerState messenger,
  String message, {
  Color? errorColor,
  Key? messageKey,
}) {
  messenger.hideCurrentSnackBar();
  showSnackBarWithInset(
    messenger,
    content: Text(message, key: messageKey),
    backgroundColor: errorColor,
  );
}
