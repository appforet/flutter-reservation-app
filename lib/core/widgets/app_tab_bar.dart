import 'dart:math' as math;
import 'dart:ui' show SemanticsRole;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';

/// 下のタブの 1 つ分。
class AppTabDestination {
  const AppTabDestination({
    required this.key,
    required this.glyph,
    required this.label,
  });

  /// 操作の対象の Key（文言の変更で壊れないもの）。
  final Key key;
  final AppIconGlyph glyph;
  final String label;
}

/// 下のタブ（要件 8・9）。お客さんとスタッフのシェルで使う。
///
/// surface の地に、上に line の線を引き、タブを横に等分に並べる。選んでいるタブは、
/// アイコンに soft の丸い地を敷き、アイコンと名前を pd の色・名前を太字にする。
/// ほかのタブは sub の色。
///
/// - タブを押すと [onSelected] を呼ぶ。選んでいるタブを押したときも呼ぶ（シェルは、
///   そのタブの最初の画面に戻す）。
/// - 読み上げでは、各タブを「タブ」として、名前・何個中何個目か・選択中かを伝える。
///   キーボードでは、Tab キーで移動し、Enter・Space で選べる。
/// - 名前の文字は、文字の大きさの設定に合わせて [maxLabelTextScale] 倍まで大きくする。
///   4 つのタブを幅 390 の画面に並べても、名前が切れたりはみ出したりしない上限。
///
/// デザイン案: docs/2-basic-design/design/Home.dc.html などの `nav`
/// （`padding:6px 8px 26px;background:surface;border-top:1px solid line`）
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  /// 名前の文字を大きくする上限（文字の大きさの設定の倍率）。
  static const double maxLabelTextScale = 1.5;

  /// キーボードで移動したタブに出す、フォーカスの枠の Key。
  @visibleForTesting
  static const focusRingKey = Key('appTabBar.focusRing');

  final List<AppTabDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    const padding = AppSizes.tabBarPadding;
    // 端末の下の安全な領域（ホームインジケータなど）の上に置く。キーボードが
    // 出ても動かないよう viewPadding で見る（AppSizes.tabBarMinBottomPadding）。
    final bottom = math.max(
      AppSizes.tabBarMinBottomPadding,
      MediaQuery.viewPaddingOf(context).bottom,
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Padding(
        padding: padding.copyWith(bottom: bottom),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: maxLabelTextScale,
          child: Semantics(
            role: SemanticsRole.tabBar,
            container: true,
            explicitChildNodes: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (index, destination) in destinations.indexed)
                  Expanded(
                    child: _Tab(
                      destination: destination,
                      selected: index == selectedIndex,
                      positionLabel: kIsWeb
                          ? null
                          : localizations.tabLabel(
                              tabIndex: index + 1,
                              tabCount: destinations.length,
                            ),
                      onTap: () => onSelected(index),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// タブ 1 つ分（印の中のアイコンと名前）。押す・キーボードで選ぶ・読み上げを受け持つ。
class _Tab extends StatefulWidget {
  const _Tab({
    required this.destination,
    required this.selected,
    required this.positionLabel,
    required this.onTap,
  });

  final AppTabDestination destination;
  final bool selected;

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
    final _Tab(:destination, :selected, :positionLabel, :onTap) = widget;
    final color = selected ? AppColors.pd : AppColors.sub;
    final indicatorRadius = BorderRadius.circular(
      AppSizes.tabIndicatorSize.height / 2,
    );
    return MergeSemantics(
      child: Semantics(
        role: SemanticsRole.tab,
        selected: selected,
        child: InkWell(
          key: destination.key,
          onTap: onTap,
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          borderRadius: BorderRadius.circular(AppSizes.buttonRadius),
          onFocusChange: (focused) => setState(() => _focused = focused),
          child: DecoratedBox(
            // キーボードで移動したタブが分かるよう、フォーカスの枠を出す
            // （指で押したときは出さない）。
            key: _focused && _keyboardMode ? AppTabBar.focusRingKey : null,
            decoration: _focused && _keyboardMode
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(AppSizes.buttonRadius),
                    border: Border.all(
                      color: AppColors.pd,
                      width: AppSizes.tabFocusRingWidth,
                    ),
                  )
                : const BoxDecoration(),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppSizes.tabItemVerticalPadding,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: selected ? AppColors.soft : null,
                      borderRadius: indicatorRadius,
                    ),
                    child: SizedBox.fromSize(
                      size: AppSizes.tabIndicatorSize,
                      child: Center(
                        child: AppIcon(
                          destination.glyph,
                          size: AppSizes.tabIconSize,
                          color: color,
                          strokeWidth: selected
                              ? AppSizes.tabSelectedIconStrokeWidth
                              : AppIcon.defaultStrokeWidth,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSizes.tabItemGap),
                  Text(
                    destination.label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppFonts.body,
                      fontSize: AppSizes.tabLabelFontSize,
                      height: AppSizes.tabLabelLineHeight,
                      color: color,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  // 「何個中何個目」は名前のあとに読む（場所は取らない）。
                  if (positionLabel case final label?)
                    Semantics(label: label, child: const SizedBox.shrink()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
