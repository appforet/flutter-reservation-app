import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// 画面下部の通知（SnackBar）が出ている間の、一覧の下に足す余白（#56）。
///
/// Scaffold は通知を本文の上に重ねて出すだけで、本文は縮まない。そのため、一覧を
/// 最後までスクロールしても、いちばん下の行が通知に隠れて押せない。
///
/// - 通知を [showSnackBarWithInset] で出すと、出きった通知の高さを、その通知を出した
///   [ScaffoldMessengerState] ごとに覚える。通知を出す共通の関数
///   （`app_snack_bar.dart`）がこれを通すので、画面ごとに測る必要はない。
/// - 一覧は、中身の末尾に [SnackBarInsetSpacer] を置く。通知が出ている間だけ、
///   通知の高さの余白になる。
///
/// Scaffold の本文の一覧（スクロールするもの）には、すべて [SnackBarInsetSpacer] を
/// 置く。本文全体（`MediaQuery` の下の padding など）で渡さないのは、一覧の多くが
/// 自分で padding を指定していて `MediaQuery` の padding を使わないことと、
/// `MediaQuery` が変わると、それを読む本文の部品がすべて作り直されるため。
final Expando<_SnackBarInset> _insets = Expando('snackBarInset');

_SnackBarInset _insetOf(ScaffoldMessengerState messenger) =>
    _insets[messenger] ??= _SnackBarInset();

/// 1 つの [ScaffoldMessengerState] の、通知の分の余白。
class _SnackBarInset {
  final height = ValueNotifier<double>(0);

  /// 出したまま、まだ閉じていない通知の数（出てくる途中・出番を待っているものを含む）。
  int openCount = 0;
}

/// [messenger] の通知が出ている間の、一覧の下に足す余白。通知がなければ 0。
ValueListenable<double> snackBarInsetOf(ScaffoldMessengerState messenger) =>
    _insetOf(messenger).height;

/// [messenger] に [content] の通知を出し、出ている間の通知の高さを覚える。
/// [backgroundColor] を渡すとその色で出す。
///
/// いまの通知は、どれも文言と色だけなので、受け取るのはその 2 つだけにしている。
/// 「元に戻す」のような action や、出している時間を変える通知を作るときは、ここに
/// 引数を足す（`showSnackBar` を直接呼ぶと、その通知には余白が付かない）。
void showSnackBarWithInset(
  ScaffoldMessengerState messenger, {
  required Widget content,
  Color? backgroundColor,
}) {
  final inset = _insetOf(messenger);
  final measure = _SnackBarMeasure(
    onMeasured: (height) => inset.height.value = height,
  );
  inset.openCount++;
  final controller = messenger.showSnackBar(
    SnackBar(
      content: _SnackBarMeasureScope(measure: measure, child: content),
      backgroundColor: backgroundColor,
      // 出てくる動き（高さが 0 から伸びる）が終わったら測る。
      onVisible: measure.scheduleMeasure,
    ),
  );
  unawaited(
    controller.closed.then((_) {
      measure.closed = true;
      inset.openCount--;
      // 次の通知に替わるときは、前の通知が閉じてから次の通知が出る。その間に 0 に
      // 戻すと一覧が跳ねるので、前の通知の高さのまま、次の通知が出きったときに
      // 次の高さに替える。
      if (inset.openCount == 0) inset.height.value = 0;
    }),
  );
}

/// 1 つの通知の高さを測る仕掛け。
///
/// 画面を移る途中は、同じ通知が閉じる画面と開く画面の両方の Scaffold に描かれる
/// ので、描かれている所をすべて覚えておき、いちばん高いものを使う。
class _SnackBarMeasure {
  _SnackBarMeasure({required this.onMeasured});

  final ValueChanged<double> onMeasured;
  final _contexts = <BuildContext>{};

  /// 閉じたか。閉じたあとは高さを覚えない。
  bool closed = false;

  bool _scheduled = false;

  /// このフレームを描いたあとに測る。
  ///
  /// 出きったとき（`onVisible`）と、通知の中身を並べ直したとき（画面の幅・向き・
  /// 文字の大きさが変わった、別の Scaffold に描かれた）に呼ぶ。`onVisible` の時点
  /// では、まだ伸びきる前のフレームの大きさなので、描いたあとに測る。
  void scheduleMeasure() {
    if (_scheduled || closed) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (closed) return;
      final height = _height();
      if (height != null) onMeasured(height);
    });
  }

  /// 出きっている通知（SnackBar 全体）の高さ。出きっているものがなければ `null`。
  double? _height() {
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
      final element = snackBar;
      if (element == null) continue;
      // 出てくる途中・閉じる途中は、高さが伸び縮みしているので使わない。
      final animation = (element.widget as SnackBar).animation;
      if (animation == null || !animation.isCompleted) continue;
      final box = element.findRenderObject();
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

  /// SnackBar は Hero のタグを中身の文字列から作るので、中身の文字列をそのまま返す
  /// （包む前と同じく、通知ごとに違うタグにする）。
  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      child.toString(minLevel: minLevel);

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
  Widget build(BuildContext context) => _OnLayout(
    onLayout: widget.measure.scheduleMeasure,
    child: widget.child,
  );
}

/// 中身を並べ直したときに [onLayout] を呼ぶ。
class _OnLayout extends SingleChildRenderObjectWidget {
  const _OnLayout({required this.onLayout, super.child});

  final VoidCallback onLayout;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderOnLayout(onLayout);

  @override
  void updateRenderObject(BuildContext context, _RenderOnLayout renderObject) {
    renderObject.onLayout = onLayout;
  }
}

class _RenderOnLayout extends RenderProxyBox {
  _RenderOnLayout(this.onLayout);

  VoidCallback onLayout;

  @override
  void performLayout() {
    super.performLayout();
    onLayout();
  }
}

/// 画面下部の通知が出ている間だけ、[child] の下に通知の高さの余白を付ける。
///
/// 一覧が画面の一部だけで、その下にも押せるもの（電話番号など）が並ぶ画面に使う。
/// 本文を通知の上までに縮めるので、一覧の中の [SnackBarInsetSpacer] は要らない。
/// 余白が変わったときに作り直すのは、余白の部品だけ（[child] は作り直さない）。
class SnackBarInsetPadding extends StatelessWidget {
  const SnackBarInsetPadding({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return child;
    return ValueListenableBuilder<double>(
      valueListenable: snackBarInsetOf(messenger),
      builder: (context, inset, child) => Padding(
        padding: EdgeInsets.only(bottom: inset),
        child: child,
      ),
      child: child,
    );
  }
}

/// 一覧の中身の末尾に置く、画面下部の通知が出ている間だけの余白。
///
/// 通知が出ている間も、いちばん下の行を通知の上までスクロールして押せる。
/// 余白が変わったときに作り直すのは、この部品だけ。
///
/// ```dart
/// ListView(
///   children: [
///     ...rows,
///     const SnackBarInsetSpacer(),
///   ],
/// )
/// ```
class SnackBarInsetSpacer extends StatelessWidget {
  const SnackBarInsetSpacer({super.key});

  @override
  Widget build(BuildContext context) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return const SizedBox.shrink();
    return ValueListenableBuilder<double>(
      valueListenable: snackBarInsetOf(messenger),
      builder: (context, inset, _) => SizedBox(height: inset),
    );
  }
}
