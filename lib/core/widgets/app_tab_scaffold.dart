import 'package:flutter/material.dart';

/// 下部タブの 1 つ分。
class AppTabDestination {
  const AppTabDestination({
    required this.key,
    required this.icon,
    required this.label,
  });

  /// 操作の対象の Key（文言の変更で壊れないもの）。
  final Key key;
  final IconData icon;
  final String label;
}

/// 下部タブのある画面の外枠（シェル）。
///
/// 下部タブの部品は [AppTabBar] だけで、ガラス風のタブバー（#36）に替えるときは
/// [AppTabBar] の中身だけを差し替える。
///
/// 中の画面の画面下部の通知（SnackBar）は、外枠ではなく、中の画面の Scaffold に
/// 出す（#53）。外枠に出すと、中の画面の下部のボタン（「保存する」など）に重なり、
/// 通知が消えるまで押せない。中の画面は、下部のボタンを `bottomNavigationBar` に
/// 置けば、通知はその上に出る。
/// シェルの外（ログイン画面など）で出した通知は、シェルに入ったときに片付ける。
class AppTabScaffold extends StatefulWidget {
  const AppTabScaffold({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.child,
    super.key,
  });

  final List<AppTabDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget child;

  @override
  State<AppTabScaffold> createState() => _AppTabScaffoldState();
}

class _AppTabScaffoldState extends State<AppTabScaffold> {
  @override
  void initState() {
    super.initState();
    // シェルの外（ログイン画面など）で出した通知は、外枠の Scaffold に出るので、
    // 中の画面の下部のボタンに重なる。シェルに入ったら片付ける。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // ScaffoldMessenger は、その下のいちばん外側の Scaffold に通知を出す。ここで
      // 包むと、外枠ではなく中の画面の Scaffold に出る。
      body: ScaffoldMessenger(child: widget.child),
      bottomNavigationBar: AppTabBar(
        destinations: widget.destinations,
        selectedIndex: widget.selectedIndex,
        onSelected: widget.onSelected,
      ),
    );
  }
}

/// 下部タブ。いまは Material の標準の `NavigationBar` で作っている。
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final List<AppTabDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return NavigationBar(
      selectedIndex: selectedIndex,
      onDestinationSelected: onSelected,
      destinations: [
        for (final destination in destinations)
          NavigationDestination(
            key: destination.key,
            icon: Icon(destination.icon),
            label: destination.label,
          ),
      ],
    );
  }
}
