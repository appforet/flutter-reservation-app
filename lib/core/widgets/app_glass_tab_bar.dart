import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/widgets/glass_tab_drag.dart';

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

/// ガラス風のタブバーの色。後ろの画面が真っ白でも真っ黒でも、タブの文字・
/// アイコンとのコントラスト比が 4.5 以上になるようにしてある（#33 要件 49）。
abstract final class AppGlassTabBarColors {
  /// 板の色（半透明）。後ろの画面はこの下にぼけて透ける。
  static final Color bar = AppColors.surface.withAlpha(0xC7);

  /// 板の縁の光。
  static final Color barBorder = AppColors.surface.withAlpha(0xD9);

  /// レンズの印の上側と下側の色。
  static final Color lensTop = AppColors.surface.withAlpha(0xF5);
  static final Color lensBottom = AppColors.soft.withAlpha(0xE0);

  /// 選んでいるタブの文字・アイコン。
  static const Color selected = AppColors.pd;

  /// 選んでいないタブの文字・アイコン。
  static const Color unselected = AppColors.ink;
}

/// 画面の下に浮いた、ガラス風の下部タブ（#36）。お客さんとスタッフのシェルで使う。
///
/// 角の丸い半透明の板に、後ろの画面をぼかして透かし、選んでいるタブにガラスの
/// レンズのような印を付ける。背景の歪み（レンズの屈折）は出さず、どの端末でも
/// 同じ軽い表現にする（README の「下部タブの見た目」）。
///
/// - タブを押すと、そのタブに移り、印がなめらかに移動する。選んでいるタブを
///   押したときも [onSelected] を呼ぶ（シェルは、そのタブの最初の画面に戻す）。
/// - タブに触れたまま左右へなぞると（長押しで待たずに）、印が大きくなって指に
///   付いて動く。指を離した位置のタブに移る。今のタブの上かタブバーの外で
///   離したら、何もしない（判定は [releasedTabIndex]）。
/// - 読み上げでは、各タブを「タブ」として、名前・何個中何個目か・選択中かを伝える。
///   キーボードでは、Tab キーで移動し、Enter・Space で選べる。
class AppGlassTabBar extends StatefulWidget {
  const AppGlassTabBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  /// タブバーの高さ。シェルは、このぶんと下の余白を、中の画面に余白として渡す。
  static const double height = 64;

  /// キーボードで移動したタブに出す、フォーカスの枠の Key。
  @visibleForTesting
  static const focusRingKey = Key('appGlassTabBar.focusRing');

  /// 板の内側の余白（印と板の縁のすき間）。
  static const double _padding = 4;

  final List<AppTabDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  State<AppGlassTabBar> createState() => _AppGlassTabBarState();
}

class _AppGlassTabBarState extends State<AppGlassTabBar> {
  /// なぞっている間の、指の位置（板の左上から）。なぞっていないときは null。
  Offset? _dragPosition;

  /// なぞって離したタブで、親（シェル）がまだ選択に反映していないもの。
  /// 反映されるまで、印をこのタブに付けたままにする（元のタブへ戻りかけない）。
  int? _pendingIndex;

  int get _count => widget.destinations.length;

  bool get _dragging => _dragPosition != null;

  /// 大きさ [barSize] の板の上の位置 [position] で指を離したときに移るタブ。
  int _releasedIndex(Offset position, Size barSize) => releasedTabIndex(
    position,
    size: barSize,
    count: _count,
    startIndex: widget.selectedIndex,
    inset: AppGlassTabBar._padding,
  );

  /// 印と文字の色を付けるタブ。なぞっている間は、指を離したときに移るタブ。
  int _shownIndex(Size barSize) {
    final position = _dragPosition;
    if (position != null) return _releasedIndex(position, barSize);
    return _pendingIndex ?? widget.selectedIndex;
  }

  @override
  void didUpdateWidget(AppGlassTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 親が作り直した＝選択を反映した（反映しなかった場合も、親の選択に従う）。
    _pendingIndex = null;
  }

  void _onDragStart(DragStartDetails details) {
    setState(() {
      _dragPosition = details.localPosition;
      _pendingIndex = null;
    });
  }

  void _onDragUpdate(DragUpdateDetails details) {
    setState(() => _dragPosition = details.localPosition);
  }

  void _onDragEnd(DragEndDetails details) {
    // 離した位置は、最後に指があった位置（ドラッグの終わりの通知は動かずに来る）。
    final position = _dragPosition;
    if (position == null) return;
    // 板の大きさは、この部品の大きさと同じ。
    final index = _releasedIndex(position, context.size!);
    // 今のタブの上か、タブバーの外で離したときは何もしない（タップと違い、
    // そのタブの最初の画面にも戻さない）。
    final changed = index != widget.selectedIndex;
    setState(() {
      _dragPosition = null;
      if (changed) _pendingIndex = index;
    });
    if (changed) widget.onSelected(index);
  }

  void _onDragCancel() {
    if (_dragging) setState(() => _dragPosition = null);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    return Container(
      height: AppGlassTabBar.height,
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        shadows: [
          BoxShadow(
            color: AppColors.ink.withAlpha(0x52),
            blurRadius: 32,
            spreadRadius: -10,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final barSize = constraints.biggest;
          final shownIndex = _shownIndex(barSize);
          return GestureDetector(
            // 触れてすぐなぞれる（長押しで待たない）。指が少し動いた
            // ところでなぞる動きになり、動かさずに離せば各タブを押した扱い。
            onPanStart: _onDragStart,
            onPanUpdate: _onDragUpdate,
            onPanEnd: _onDragEnd,
            onPanCancel: _onDragCancel,
            child: Stack(
              children: [
                // 板: 後ろの画面をぼかして透かす。ぼかしは板の形で切り抜く。
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(
                      AppGlassTabBar.height / 2,
                    ),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: AppGlassTabBarColors.bar,
                          shape: StadiumBorder(
                            side: BorderSide(
                              color: AppGlassTabBarColors.barBorder,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // 印とタブの並び。印は板の切り抜きの外に置き、なぞっている間に
                // 大きくなったとき、板からはみ出して見えるようにする。
                Padding(
                  padding: const EdgeInsets.all(AppGlassTabBar._padding),
                  child: Stack(
                    children: [
                      _lens(shownIndex, barSize),
                      Semantics(
                        role: SemanticsRole.tabBar,
                        container: true,
                        explicitChildNodes: true,
                        child: Row(
                          children: [
                            for (final (index, destination)
                                in widget.destinations.indexed)
                              Expanded(
                                child: _Tab(
                                  destination: destination,
                                  selected: index == widget.selectedIndex,
                                  highlighted: index == shownIndex,
                                  positionLabel: kIsWeb
                                      ? null
                                      : localizations.tabLabel(
                                          tabIndex: index + 1,
                                          tabCount: _count,
                                        ),
                                  onTap: () => widget.onSelected(index),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// 選んでいるタブ（なぞっている間は指の下）に付ける、ガラスのレンズのような印。
  Widget _lens(int shownIndex, Size barSize) {
    // 印はタブの並び（板の内側）の中に置く。
    const padding = AppGlassTabBar._padding;
    final trackWidth = barSize.width - padding * 2;
    final cellWidth = trackWidth / _count;
    final position = _dragPosition;
    // なぞっている間は、指がタブバーの中にある限り、印を指に付いて動かす。
    // 外に出たら、離したときに戻るタブ（選んでいるタブ）に印を戻す。
    final follow = position != null && isOnTabBar(position, size: barSize);
    final left = follow
        ? (position.dx - padding - cellWidth / 2).clamp(
            0.0,
            trackWidth - cellWidth,
          )
        : shownIndex * cellWidth;
    return AnimatedPositioned(
      duration: follow ? Duration.zero : const Duration(milliseconds: 320),
      curve: Curves.easeOutBack,
      left: left,
      top: 0,
      bottom: 0,
      width: cellWidth,
      child: AnimatedScale(
        scale: _dragging ? 1.18 : 1,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: StadiumBorder(
              side: BorderSide(color: AppColors.surface.withAlpha(0xF2)),
            ),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppGlassTabBarColors.lensTop,
                AppGlassTabBarColors.lensBottom,
              ],
            ),
            shadows: [
              BoxShadow(
                color: AppColors.primary.withAlpha(0x38),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// タブ 1 つ分（アイコンと名前）。押す・キーボードで選ぶ・読み上げを受け持つ。
class _Tab extends StatefulWidget {
  const _Tab({
    required this.destination,
    required this.selected,
    required this.highlighted,
    required this.positionLabel,
    required this.onTap,
  });

  final AppTabDestination destination;

  /// 選んでいるタブか（読み上げの「選択中」）。
  final bool selected;

  /// 印の色を付けるか（なぞっている間は、指の下のタブ）。
  final bool highlighted;

  /// 読み上げで名前に続けて読む「何個中何個目」。Web では、ブラウザが役割
  /// （タブ）から読むので付けない。
  final String? positionLabel;

  final VoidCallback onTap;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  /// キーボードなどでフォーカスしているか。
  bool _focused = false;

  /// キーボードで操作しているか（フォーカスの枠を出すか）。タッチ・マウスに
  /// 切り替わったら枠を消すよう、変化を聞く。
  bool _keyboardMode =
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_onHighlightModeChanged);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onHighlightModeChanged);
    super.dispose();
  }

  void _onHighlightModeChanged(FocusHighlightMode mode) {
    final keyboardMode = mode == FocusHighlightMode.traditional;
    if (keyboardMode != _keyboardMode) {
      setState(() => _keyboardMode = keyboardMode);
    }
  }

  @override
  Widget build(BuildContext context) {
    final _Tab(:destination, :selected, :highlighted, :positionLabel, :onTap) =
        widget;
    final color = highlighted
        ? AppGlassTabBarColors.selected
        : AppGlassTabBarColors.unselected;
    return MergeSemantics(
      child: Semantics(
        role: SemanticsRole.tab,
        selected: selected,
        child: InkWell(
          key: destination.key,
          onTap: onTap,
          customBorder: const StadiumBorder(),
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          onFocusChange: (focused) => setState(() => _focused = focused),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // キーボードで移動したタブが分かるよう、フォーカスの枠を出す
              // （指で押したときは出さない）。
              if (_focused && _keyboardMode)
                const Positioned.fill(
                  key: AppGlassTabBar.focusRingKey,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: AppGlassTabBarColors.selected,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 2,
                children: [
                  Icon(destination.icon, size: 24, color: color),
                  Text(
                    destination.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.3,
                      color: color,
                      fontWeight: highlighted
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ],
              ),
              if (positionLabel case final label?) Semantics(label: label),
            ],
          ),
        ),
      ),
    );
  }
}
