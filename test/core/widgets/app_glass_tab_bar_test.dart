import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/widgets/app_glass_tab_bar.dart';

const _keys = [Key('tab.0'), Key('tab.1'), Key('tab.2')];

const _destinations = [
  AppTabDestination(key: Key('tab.0'), icon: Icons.home, label: 'ホーム'),
  AppTabDestination(key: Key('tab.1'), icon: Icons.event, label: '予約する'),
  AppTabDestination(key: Key('tab.2'), icon: Icons.list, label: '予約一覧'),
];

/// タブバーを幅 390 の画面の下に置く。選ばれたタブの番号を [selections] に記録する。
class _Harness {
  _Harness(this.tester);

  final WidgetTester tester;
  final selections = <int>[];
  int selected = 0;

  /// 選ばれたタブを、親が反映する。null のときは、まだ反映していない。
  StateSetter? _setState;

  /// [applySelection] が false のときは、選ばれても親はすぐには反映しない
  /// （経路の切り替えが次のフレームに遅れる場合）。[apply] で反映する。
  Future<void> pump({int initial = 0, bool applySelection = true}) async {
    selected = initial;
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ja'),
        supportedLocales: const [Locale('ja')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: StatefulBuilder(
          builder: (context, setState) {
            _setState = setState;
            return Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  child: AppGlassTabBar(
                    destinations: _destinations,
                    selectedIndex: selected,
                    onSelected: (index) {
                      selections.add(index);
                      if (applySelection) setState(() => selected = index);
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// 親が [index] を選んだ状態にする。
  void apply(int index) => _setState!(() => selected = index);

  /// [index] のタブの名前の文字の色。
  Color? labelColor(int index) => tester
      .widget<Text>(
        find.descendant(
          of: find.byKey(_keys[index]),
          matching: find.byType(Text),
        ),
      )
      .style
      ?.color;

  Offset centerOf(int index) => tester.getCenter(find.byKey(_keys[index]));
}

void main() {
  testWidgets('別のタブを押すと、そのタブが選ばれる', (tester) async {
    final harness = _Harness(tester);
    await harness.pump();

    await tester.tap(find.byKey(_keys[2]));
    await tester.pumpAndSettle();

    expect(harness.selections, [2]);
  });

  testWidgets('選んでいるタブを押しても、そのタブを選んだことを伝える（タブの最初の画面に戻すため）', (
    tester,
  ) async {
    final harness = _Harness(tester);
    await harness.pump(initial: 1);

    await tester.tap(find.byKey(_keys[1]));
    await tester.pumpAndSettle();

    expect(harness.selections, [1]);
  });

  group('なぞる', () {
    double lensScale(WidgetTester tester) => tester
        .widget<AnimatedScale>(
          find.descendant(
            of: find.byType(AppGlassTabBar),
            matching: find.byType(AnimatedScale),
          ),
        )
        .scale;

    testWidgets('タブに触れてすぐ右へなぞり（待たずに）、離した位置のタブに移る', (tester) async {
      final harness = _Harness(tester);
      await harness.pump();

      final gesture = await tester.startGesture(harness.centerOf(0));
      await gesture.moveTo(harness.centerOf(1));
      await tester.pump();
      await gesture.moveTo(harness.centerOf(2));
      await tester.pump();
      expect(harness.selections, isEmpty, reason: '離すまでは移らない');
      expect(lensScale(tester), greaterThan(1), reason: 'なぞっている間は印が大きくなる');
      await gesture.up();
      await tester.pumpAndSettle();

      expect(harness.selections, [2]);
      expect(lensScale(tester), 1, reason: '離したら印は元の大きさに戻る');
    });

    testWidgets('なぞっている間、大きくなった印は板の形で切られず、板より高くなる', (tester) async {
      final harness = _Harness(tester);
      await harness.pump();
      final lens = find.descendant(
        of: find.byType(AppGlassTabBar),
        matching: find.byType(AnimatedScale),
      );
      expect(
        find.ancestor(of: lens, matching: find.byType(ClipRRect)),
        findsNothing,
        reason: '印は、ぼかしの切り抜きの外に置く',
      );

      final gesture = await tester.startGesture(harness.centerOf(0));
      await gesture.moveTo(harness.centerOf(1));
      await tester.pumpAndSettle();

      // 印（AnimatedScale の中の DecoratedBox）の、描かれる大きさ。
      final box = tester.renderObject<RenderBox>(
        find.descendant(of: lens, matching: find.byType(DecoratedBox)),
      );
      final top = box.localToGlobal(Offset.zero).dy;
      final bottom = box.localToGlobal(box.size.bottomLeft(Offset.zero)).dy;
      final bar = tester.getRect(find.byType(AppGlassTabBar));
      expect(bottom - top, greaterThan(bar.height), reason: '縦にも大きくなる');
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('長押ししてからなぞっても、離した位置のタブに移る', (tester) async {
      final harness = _Harness(tester);
      await harness.pump();

      final gesture = await tester.startGesture(harness.centerOf(0));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await gesture.moveTo(harness.centerOf(1));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(harness.selections, [1]);
    });

    testWidgets('なぞって、なぞり始める前のタブ（選んでいるタブ）の上で離したら、何もしない（最初の画面に戻さない）', (
      tester,
    ) async {
      final harness = _Harness(tester);
      await harness.pump(initial: 1);

      final gesture = await tester.startGesture(harness.centerOf(1));
      await gesture.moveTo(harness.centerOf(2));
      await tester.pump();
      await gesture.moveTo(harness.centerOf(1));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(harness.selections, isEmpty);
    });

    testWidgets('離したあと、親が選択を反映するまでの間も、離したタブに印を付けたままにする', (
      tester,
    ) async {
      final harness = _Harness(tester);
      await harness.pump(applySelection: false);

      final gesture = await tester.startGesture(harness.centerOf(0));
      await gesture.moveTo(harness.centerOf(2));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      expect(harness.selections, [2]);
      expect(
        harness.labelColor(2),
        AppGlassTabBarColors.selected,
        reason: '元のタブ（ホーム）へ戻りかけない',
      );

      harness.apply(2);
      await tester.pumpAndSettle();
      expect(harness.labelColor(2), AppGlassTabBarColors.selected);
      expect(harness.labelColor(0), AppGlassTabBarColors.unselected);
    });

    testWidgets('なぞったあと、タブバーの外（上）で指を離したら、なぞり始める前のタブのまま', (
      tester,
    ) async {
      final harness = _Harness(tester);
      await harness.pump(initial: 1);

      final gesture = await tester.startGesture(harness.centerOf(1));
      await gesture.moveTo(harness.centerOf(2));
      await tester.pump();
      await gesture.moveTo(harness.centerOf(2) - const Offset(0, 120));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(harness.selections, isEmpty);
      expect(harness.selected, 1);
    });
  });

  testWidgets('読み上げで、各タブの名前・何個中何個目か・選択中かを伝える', (tester) async {
    final semantics = tester.ensureSemantics();
    final harness = _Harness(tester);
    await harness.pump(initial: 1);

    for (final (index, label) in ['ホーム', '予約する', '予約一覧'].indexed) {
      expect(
        tester.getSemantics(find.byKey(_keys[index])),
        matchesSemantics(
          label: '$label\nタブ: ${index + 1}/3',
          isSelected: index == 1,
          hasSelectedState: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
        reason: label,
      );
      expect(
        tester.getSemantics(find.byKey(_keys[index])).getSemanticsData().role,
        SemanticsRole.tab,
        reason: '読み上げで「タブ」と伝える',
      );
    }
    semantics.dispose();
  });

  testWidgets('キーボードで移動したタブに、フォーカスの枠を出す', (tester) async {
    final harness = _Harness(tester);
    await harness.pump();
    Finder ringIn(int index) => find.descendant(
      of: find.byKey(_keys[index]),
      matching: find.byKey(AppGlassTabBar.focusRingKey),
    );
    expect(find.byKey(AppGlassTabBar.focusRingKey), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(ringIn(0), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(ringIn(0), findsNothing);
    expect(ringIn(1), findsOneWidget);
  });

  testWidgets('キーボードで移動したあと、タッチに切り替えたら、フォーカスの枠を消す', (tester) async {
    final harness = _Harness(tester);
    await harness.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(find.byKey(AppGlassTabBar.focusRingKey), findsOneWidget);

    // タブバーの外（画面の上のほう）に触れる。
    await tester.tapAt(const Offset(195, 100));
    await tester.pump();

    expect(find.byKey(AppGlassTabBar.focusRingKey), findsNothing);
    expect(harness.selections, isEmpty);
  });

  testWidgets('キーボードの Tab キーでタブを移動し、Enter・Space で選べる', (tester) async {
    final harness = _Harness(tester);
    await harness.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(harness.selections, [1], reason: '2 個目のタブで Enter');

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(harness.selections, [1, 2], reason: '3 個目のタブで Space');
  });

  group('後ろの画面が明るくても暗くても、タブの文字・アイコンが読める（コントラスト比 4.5 以上）', () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    for (final (name, background) in [
      ('白', const Color(0xFFFFFFFF)),
      ('黒', const Color(0xFF000000)),
    ]) {
      test('後ろが$name', () {
        final bar = Color.alphaBlend(AppGlassTabBarColors.bar, background);
        // 印の色は上から下へ変わる。文字の位置にかかわらず、濃いほうの下側で確かめる。
        final lens = Color.alphaBlend(AppGlassTabBarColors.lensBottom, bar);
        expect(
          contrast(AppGlassTabBarColors.unselected, bar),
          greaterThanOrEqualTo(4.5),
          reason: '選んでいないタブ',
        );
        expect(
          contrast(AppGlassTabBarColors.selected, lens),
          greaterThanOrEqualTo(4.5),
          reason: '選んでいるタブ',
        );
      });
    }
  });
}
