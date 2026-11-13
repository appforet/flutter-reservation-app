import 'package:flutter/material.dart';

/// 画面をスマホの幅で表示する枠。広い画面では中央に寄せ、幅を固定する。
///
/// 枠の中の部品には、枠の大きさを画面の大きさ（`MediaQuery` の `size`）として
/// 伝える。日付の選択などの部品が、ウィンドウ全体の大きさを見て横向き用の
/// 表示に切り替わるのを防ぐためである。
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
          child: LayoutBuilder(
            builder: (context, constraints) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(size: constraints.biggest),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
