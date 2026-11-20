import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:reservation_app/core/widgets/app_glass_tab_bar.dart';

export 'package:reservation_app/core/widgets/app_glass_tab_bar.dart'
    show AppTabDestination;

/// 下部タブのある画面の外枠（シェル）。
///
/// 下部タブは、画面の下に浮いたガラス風のタブバー [AppGlassTabBar]（#36）で、
/// 中の画面の上に重ねて置く（中の画面はタブバーの後ろまで広がり、透けて見える）。
/// タブバーに隠れるぶん（タブバーの高さと下の余白）は、中の画面に `MediaQuery` の
/// `padding`・`viewPadding` の下の余白として渡す（#33 技術的な決定 14）。中の画面は
/// タブバーの高さを知らなくてよく、この余白に従えば最後の行まで見られる。
/// - `ListView` などは、`padding` を指定しなければ自動でこの余白を空ける。指定する
///   ときは、`MediaQuery.paddingOf(context).bottom` を下の余白に足す。
/// - 画面の Scaffold の `floatingActionButton` は、この余白の上に置かれる。
/// - 画面の Scaffold の `bottomNavigationBar` に置く部品（「保存する」など）は、
///   `SafeArea` などでこの余白を空ける。そのときの本文は、その部品の上で終わる。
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

  /// タブバーと画面の左右の縁のすき間（デザイン案）。
  static const double _barSideMargin = 16;

  /// タブバーと画面の下の縁のすき間（デザイン案）。端末の下の安全な領域が
  /// これより広いときは、その上に置く。
  static const double _barBottomMargin = 20;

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
    final media = MediaQuery.of(context);
    final theme = Theme.of(context);
    // タブバーの下のすき間。端末の下の安全な領域（ホームインジケータなど）が
    // 広ければ、その上に置く（キーボードが出ても動かないよう viewPadding で見る）。
    final barBottom = math.max(
      media.viewPadding.bottom,
      AppTabScaffold._barBottomMargin,
    );
    final obscured = barBottom + AppGlassTabBar.height;
    // キーボードが出ているときは、中の画面をキーボードの上で終わらせ、タブバーは
    // キーボードの後ろに残す。中の画面に渡す余白は、キーボードに隠れていない
    // タブバーのぶんだけにする（Flutter の padding と viewInsets の関係に合わせる）。
    final keyboard = media.viewInsets.bottom;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(bottom: keyboard),
            child: MediaQuery(
              data: media
                  .removeViewInsets(removeBottom: true)
                  .copyWith(
                    padding: media.padding.copyWith(
                      bottom: math.max(0, obscured - keyboard),
                    ),
                    viewPadding: media.viewPadding.copyWith(bottom: obscured),
                  ),
              // ScaffoldMessenger は、その下のいちばん外側の Scaffold に通知を出す。
              // ここで包むと、外枠ではなく中の画面の Scaffold に出る。
              child: ScaffoldMessenger(
                child: Theme(
                  // 通知は浮いた形にする。帯の形（fixed）は、下部のボタンのない
                  // 画面でタブバーのぶんの余白を中に取り込み、画面の下の端まで
                  // 伸びる。浮いた形はその余白の上に出る。
                  data: theme.copyWith(
                    snackBarTheme: theme.snackBarTheme.copyWith(
                      behavior: SnackBarBehavior.floating,
                    ),
                  ),
                  child: widget.child,
                ),
              ),
            ),
          ),
          Positioned(
            left: AppTabScaffold._barSideMargin,
            right: AppTabScaffold._barSideMargin,
            bottom: barBottom,
            child: AppGlassTabBar(
              destinations: widget.destinations,
              selectedIndex: widget.selectedIndex,
              onSelected: widget.onSelected,
            ),
          ),
        ],
      ),
    );
  }
}
