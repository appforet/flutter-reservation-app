import 'package:flutter/material.dart';
import 'package:reservation_app/core/widgets/app_tab_bar.dart';

export 'package:reservation_app/core/widgets/app_tab_bar.dart'
    show AppTabDestination;

/// 下のタブのある画面の外枠（シェル）。
///
/// 下のタブ [AppTabBar] は、画面の下の端に置き、中の画面はその上で終わる
/// （中の画面はタブに隠れないので、タブの高さを知らなくてよい）。端末の下の安全な
/// 領域は下のタブが受け持つので、中の画面に渡す `MediaQuery` の下の余白は 0 になる。
/// キーボードが出ているときは、中の画面はキーボードの上で終わり、下のタブは
/// キーボードの後ろに残る。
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
    final theme = Theme.of(context);
    return Scaffold(
      // ScaffoldMessenger は、その下のいちばん外側の Scaffold に通知を出す。
      // ここで包むと、外枠ではなく中の画面の Scaffold に出る。
      body: ScaffoldMessenger(
        child: Theme(
          // 通知は浮いた形にする（中の画面の下部のボタン・浮いたボタンの上に出す）。
          data: theme.copyWith(
            snackBarTheme: theme.snackBarTheme.copyWith(
              behavior: SnackBarBehavior.floating,
            ),
          ),
          child: widget.child,
        ),
      ),
      bottomNavigationBar: AppTabBar(
        destinations: widget.destinations,
        selectedIndex: widget.selectedIndex,
        onSelected: widget.onSelected,
      ),
    );
  }
}
