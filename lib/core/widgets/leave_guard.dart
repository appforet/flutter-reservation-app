import 'package:flutter/widgets.dart';

/// 開いている画面に「離れてよいか」を確かめる処理。離れてよければ `true`。
typedef LeaveCheck = Future<bool> Function();

/// 下のタブで画面を離れる前に、開いている画面に「離れてよいか」を確かめる口
/// （#134 技術的な決定 8）。
///
/// 下のタブの外枠（シェル）が 1 つ持ち、[LeaveGuardScope] で中の画面に渡す。
/// 保存していない入力がある画面は [LeaveGuard] で確かめる処理を置き、タブの部品は、
/// タブを切り替える前に [check] を呼ぶ。
///
/// 端末の戻る・上部のバーの戻るは、各画面が `PopScope` と自分の処理で受け持つ。
/// Web 版のブラウザの戻る・再読み込み・タブを閉じる操作は確かめない（#134 L12）。
///
/// 確かめる画面が重なったとき（確かめる画面の上に、確かめる画面を開いたとき）は、
/// いちばん上の画面のものを使う。上の画面が閉じたら、下の画面のものに戻る。
class LeaveGuardRegistry {
  final _checks = <LeaveCheck>[];

  /// いちばん上の画面が置いた確かめる処理。置いていなければ `null`（そのまま離れてよい）。
  LeaveCheck? get check => _checks.lastOrNull;

  void _register(LeaveCheck check) => _checks.add(check);

  void _unregister(LeaveCheck check) =>
      _checks.removeWhere((each) => identical(each, check));
}

/// [LeaveGuardRegistry] を、その下の画面に渡す。
class LeaveGuardScope extends InheritedWidget {
  const LeaveGuardScope({
    required this.registry,
    required super.child,
    super.key,
  });

  final LeaveGuardRegistry registry;

  /// [context] の上の [LeaveGuardRegistry]。下のタブの外にいれば `null`。
  static LeaveGuardRegistry? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LeaveGuardScope>()?.registry;

  @override
  bool updateShouldNotify(LeaveGuardScope oldWidget) =>
      !identical(registry, oldWidget.registry);
}

/// 下のタブで離れる前に、[check] で「離れてよいか」を確かめる（#134 技術的な決定 8）。
///
/// 画面にある間だけ確かめる処理を置き、画面がなくなったら外す。
class LeaveGuard extends StatefulWidget {
  const LeaveGuard({required this.check, required this.child, super.key});

  /// 離れてよいかを確かめる処理。離れてよければ `true`。
  final LeaveCheck check;

  final Widget child;

  @override
  State<LeaveGuard> createState() => _LeaveGuardState();
}

class _LeaveGuardState extends State<LeaveGuard> {
  LeaveGuardRegistry? _registry;

  /// 置く処理。作り直された [LeaveGuard] の [LeaveGuard.check] を、いつも呼ぶ。
  /// 外すときに同じものか比べるので、1 つだけ作っておく。
  late final LeaveCheck _check = _callCheck;

  Future<bool> _callCheck() => widget.check();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final registry = LeaveGuardScope.maybeOf(context);
    if (identical(registry, _registry)) return;
    _registry?._unregister(_check);
    _registry = registry?.._register(_check);
  }

  @override
  void dispose() {
    _registry?._unregister(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
