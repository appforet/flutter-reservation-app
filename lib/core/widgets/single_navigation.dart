import 'package:flutter/widgets.dart';

/// 画面を開く操作を、二度押しで 2 回行わないための mixin。
///
/// 押してから次の描画が終わるまで（開いた画面がいちばん上に来るまで）は、
/// 次の操作を受け付けない。その後は、この画面がいちばん上にあるときだけ受け付ける。
///
/// 開いた画面から戻ってくるのを待つ（`push` の Future を待つ）形にはしない。
/// go_router の `push` の Future は「戻る」で閉じたときにしか終わらず、
/// タブで移ったときなどは終わらないので、受け付けないままになるためである。
mixin SingleNavigation<T extends StatefulWidget> on State<T> {
  bool _navigating = false;

  /// [navigate] を 1 回だけ行う。押した直後の 2 回目や、ほかの画面の下に
  /// あるときは何もしない。
  void navigateOnce(VoidCallback navigate) {
    if (_navigating || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _navigating = true;
    navigate();
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _navigating = false)
      ..ensureVisualUpdate();
  }
}
