import 'package:flutter/material.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 読み込みに失敗したときの「再試行」（要件 58）。
///
/// テーマのままの枠線のボタンで、幅は文字に合わせ、余白はテーマの既定のまま。
/// `AppOutlinedButton`（横幅いっぱい）とは見た目が違うので、別の部品にしている。
///
/// [buttonKey] は中の [OutlinedButton] に付ける（テストが Key で探すボタンの型を変えない）。
class RetryButton extends StatelessWidget {
  const RetryButton({required this.onPressed, this.buttonKey, super.key});

  /// 押したときの処理（読み直す）。
  final VoidCallback onPressed;

  /// 中の [OutlinedButton] の Key。
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    key: buttonKey,
    onPressed: onPressed,
    child: Text(AppLocalizations.of(context).retry),
  );
}
