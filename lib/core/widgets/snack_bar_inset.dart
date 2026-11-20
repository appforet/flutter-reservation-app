import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// 画面下部の通知（SnackBar）が出ている間の、一覧の下に足す余白（#56）。
///
/// Scaffold は通知を本文の上に重ねて出すだけで、本文は縮まない。そのため、一覧を
/// 最後までスクロールしても、いちばん下の行が通知に隠れて押せない。通知を
/// [showSnackBarWithInset] で出すと、出きったときの通知の高さを、その通知を出した
/// [ScaffoldMessengerState] ごとに覚える。一覧は [SnackBarInsetBuilder] で、その高さを
/// 下の余白に足す。通知が閉じたら 0 に戻る。
///
/// 画面ごとに通知の高さを測らずに済むよう、通知を出す共通の関数
/// （`app_snack_bar.dart`）がこれを通す。
final Expando<ValueNotifier<double>> _insets = Expando('snackBarInset');

/// [messenger] の通知が出ている間の、一覧の下に足す余白。通知がなければ 0。
ValueListenable<double> snackBarInsetOf(ScaffoldMessengerState messenger) =>
    _notifierOf(messenger);

ValueNotifier<double> _notifierOf(ScaffoldMessengerState messenger) =>
    _insets[messenger] ??= ValueNotifier(0);

/// [messenger] に [content] の通知を出し、出ている間の通知の高さを覚える。
/// [backgroundColor] を渡すとその色で出す。
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBarWithInset(
  ScaffoldMessengerState messenger, {
  required Widget content,
  Color? backgroundColor,
}) {
  final notifier = _notifierOf(messenger);
  final measure = _SnackBarMeasure();
  final controller = messenger.showSnackBar(
    SnackBar(
      content: _SnackBarMeasureScope(measure: measure, child: content),
      backgroundColor: backgroundColor,
      // 出てくる動き（高さが 0 から伸びる）が終わってから測る。onVisible の時点では、
      // まだ伸びきる前のフレームの大きさなので、そのフレームを描いたあとに測る。
      onVisible: () => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (measure.closed) return;
        final height = measure.height();
        if (height != null) {
          notifier.value = height;
          measure.shown = true;
        }
      }),
    ),
  );
  // 前の通知が閉じてから次の通知が出るので、閉じたら 0 に戻してよい。ただし、
  // 出きる前に閉じた通知は、高さを覚えていないので何もしない。
  unawaited(
    controller.closed.then((_) {
      measure.closed = true;
      if (measure.shown) notifier.value = 0;
    }),
  );
  return controller;
}

/// 1 つの通知の高さを測る仕掛け。
///
/// 画面を移る途中は、同じ通知が閉じる画面と開く画面の両方の Scaffold に描かれる
/// ので、描かれている所をすべて覚えておき、いちばん高いものを使う。
class _SnackBarMeasure {
  final _contexts = <BuildContext>{};

  /// 出きったことがあるか（高さを覚えたか）。
  bool shown = false;

  /// 閉じたか。閉じたあとは高さを覚えない。
  bool closed = false;

  /// 通知（SnackBar 全体）の高さ。描かれていなければ `null`。
  double? height() {
    double? result;
    for (final context in _contexts) {
      Element? snackBar;
      context.visitAncestorElements((element) {
        if (element.widget is SnackBar) {
          snackBar = element;
          return false;
        }
        return true;
      });
      final box = snackBar?.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        final height = box.size.height;
        if (result == null || height > result) result = height;
      }
    }
    return result;
  }
}

class _SnackBarMeasureScope extends StatefulWidget {
  const _SnackBarMeasureScope({required this.measure, required this.child});

  final _SnackBarMeasure measure;
  final Widget child;

  @override
  State<_SnackBarMeasureScope> createState() => _SnackBarMeasureScopeState();
}

class _SnackBarMeasureScopeState extends State<_SnackBarMeasureScope> {
  @override
  void initState() {
    super.initState();
    widget.measure._contexts.add(context);
  }

  @override
  void dispose() {
    widget.measure._contexts.remove(context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 画面下部の通知が出ている間の余白 `inset` を渡して、一覧を作る。
///
/// 一覧の下の余白に `inset` を足すと、通知が出ている間も、いちばん下の行を通知の
/// 上までスクロールして押せる。
///
/// ```dart
/// SnackBarInsetBuilder(
///   builder: (context, inset) => ListView(
///     padding: EdgeInsets.only(bottom: 16 + inset),
///     children: [...],
///   ),
/// )
/// ```
class SnackBarInsetBuilder extends StatelessWidget {
  const SnackBarInsetBuilder({required this.builder, super.key});

  final Widget Function(BuildContext context, double inset) builder;

  @override
  Widget build(BuildContext context) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return builder(context, 0);
    return ValueListenableBuilder<double>(
      valueListenable: snackBarInsetOf(messenger),
      builder: (context, inset, _) => builder(context, inset),
    );
  }
}
