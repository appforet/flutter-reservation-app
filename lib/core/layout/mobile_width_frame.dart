import 'package:flutter/material.dart';

/// 画面をスマホの幅で表示する枠。広い画面では中央に寄せ、幅を固定する。
class MobileWidthFrame extends StatelessWidget {
  const MobileWidthFrame({required this.child, super.key});

  static const maxWidth = 480.0;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      ),
    );
  }
}
