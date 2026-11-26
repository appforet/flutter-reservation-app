import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_tab_bar.dart';

const _keys = [
  Key('tab.0'),
  Key('tab.1'),
  Key('tab.2'),
  Key('tab.3'),
];

/// お客さんの 4 つのタブ（いちばん長い名前の「マイページ」を含む）。
const _destinations = [
  AppTabDestination(key: Key('tab.0'), glyph: AppIconGlyph.home, label: 'ホーム'),
  AppTabDestination(
    key: Key('tab.1'),
    glyph: AppIconGlyph.calendar,
    label: '予約する',
  ),
  AppTabDestination(key: Key('tab.2'), glyph: AppIconGlyph.shop, label: 'お店'),
  AppTabDestination(
    key: Key('tab.3'),
    glyph: AppIconGlyph.person,
    label: 'マイページ',
  ),
];

/// タブを幅 390 の画面の下に置く。選ばれたタブの番号を [selections] に記録する。
class _Harness {
  _Harness(this.tester);

  final WidgetTester tester;
  final selections = <int>[];

  Future<void> pump({int selected = 0, double textScale = 1}) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ja'),
        supportedLocales: const [Locale('ja')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          bottomNavigationBar: AppTabBar(
            destinations: _destinations,
            selectedIndex: selected,
            onSelected: selections.add,
          ),
        ),
      ),
    );
  }

  /// [index] のタブの名前。
  Text label(int index) => tester.widget<Text>(
    find.descendant(of: find.byKey(_keys[index]), matching: find.byType(Text)),
  );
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
    await harness.pump(selected: 1);

    await tester.tap(find.byKey(_keys[1]));
    await tester.pumpAndSettle();

    expect(harness.selections, [1]);
  });

  testWidgets('選んでいるタブは pd の色の太字、ほかのタブは sub の色', (tester) async {
    final harness = _Harness(tester);
    await harness.pump(selected: 2);

    for (var index = 0; index < 4; index++) {
      final style = harness.label(index).style!;
      expect(
        style.color,
        index == 2 ? AppColors.pd : AppColors.sub,
        reason: '$index',
      );
      expect(
        style.fontWeight,
        index == 2 ? FontWeight.w700 : FontWeight.w500,
        reason: '$index',
      );
    }
  });

  testWidgets('タブは横幅を 4 等分し、上に line の線を引く', (tester) async {
    final harness = _Harness(tester);
    await harness.pump();

    final widths = [
      for (final key in _keys) tester.getSize(find.byKey(key)).width,
    ];
    expect(widths.toSet(), hasLength(1));
    expect(widths.first, (390 - 16) / 4);
    final bar = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(AppTabBar),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final decoration = bar.decoration as BoxDecoration;
    expect(decoration.color, AppColors.surface);
    expect((decoration.border! as Border).top.color, AppColors.line);
  });

  testWidgets('文字の大きさ 2.0 でも、4 つのタブの名前がはみ出さず、1 行に収まる', (tester) async {
    final harness = _Harness(tester);
    await harness.pump(textScale: 2);

    expect(tester.takeException(), isNull, reason: 'はみ出しの警告が出ない');
    for (var index = 0; index < 4; index++) {
      final tab = tester.getRect(find.byKey(_keys[index]));
      final labelFinder = find.descendant(
        of: find.byKey(_keys[index]),
        matching: find.byType(Text),
      );
      final label = tester.getRect(labelFinder);
      expect(label.left, greaterThanOrEqualTo(tab.left), reason: '$index');
      expect(label.right, lessThanOrEqualTo(tab.right), reason: '$index');
      final paragraph = tester.renderObject<RenderParagraph>(labelFinder);
      expect(paragraph.didExceedMaxLines, isFalse, reason: '$index');
      expect(
        paragraph.getMaxIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(tab.width),
        reason: '$index の名前は折り返さずに収まる',
      );
    }
    expect(
      tester.getRect(find.byType(AppTabBar)).bottom,
      844,
      reason: 'タブは画面の中に収まる',
    );
  });

  testWidgets('読み上げで、各タブの名前・何個中何個目か・選択中かを伝える', (tester) async {
    final semantics = tester.ensureSemantics();
    final harness = _Harness(tester);
    await harness.pump(selected: 1);

    for (final (index, label) in ['ホーム', '予約する', 'お店', 'マイページ'].indexed) {
      expect(
        tester.getSemantics(find.byKey(_keys[index])),
        matchesSemantics(
          label: '$label\nタブ: ${index + 1}/4',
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
      matching: find.byKey(AppTabBar.focusRingKey),
    );
    expect(find.byKey(AppTabBar.focusRingKey), findsNothing);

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
    expect(find.byKey(AppTabBar.focusRingKey), findsOneWidget);

    // タブの外（画面の上のほう）に触れる。
    await tester.tapAt(const Offset(195, 100));
    await tester.pump();

    expect(find.byKey(AppTabBar.focusRingKey), findsNothing);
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
}
