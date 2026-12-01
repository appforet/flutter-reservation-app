import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';

import '../../support/component_host.dart';

void main() {
  group('線の形（デザイン案の SVG と同じ範囲）', () {
    // SVG の座標から求めた、線の中心の外接の四角（24×24 の枠の座標）。
    final expected = {
      AppIconGlyph.chevronLeft: const Rect.fromLTRB(9, 6, 15, 18),
      AppIconGlyph.chevronRight: const Rect.fromLTRB(9, 6, 15, 18),
      AppIconGlyph.check: const Rect.fromLTRB(5, 7, 19, 17),
      AppIconGlyph.list: const Rect.fromLTRB(4.5, 6, 20, 18),
      AppIconGlyph.image: const Rect.fromLTRB(3, 4, 21, 20),
      AppIconGlyph.calendar: const Rect.fromLTRB(3, 3, 21, 21),
      AppIconGlyph.yen: const Rect.fromLTRB(6, 4, 18, 20),
      AppIconGlyph.person: const Rect.fromLTRB(4, 4, 20, 21),
      AppIconGlyph.eye: const Rect.fromLTRB(2, 5, 22, 19),
      AppIconGlyph.eyeOff: const Rect.fromLTRB(2, 3, 22, 21),
      AppIconGlyph.trash: const Rect.fromLTRB(4, 4, 20, 20),
      AppIconGlyph.logout: const Rect.fromLTRB(6, 4, 19, 20),
      AppIconGlyph.bell: const Rect.fromLTRB(4, 5, 20, 21),
      AppIconGlyph.info: const Rect.fromLTRB(3, 3, 21, 21),
      AppIconGlyph.lock: const Rect.fromLTRB(5, 3, 19, 21),
      AppIconGlyph.home: const Rect.fromLTRB(3, 3, 21, 21),
      AppIconGlyph.shop: const Rect.fromLTRB(3, 4, 21, 20),
      AppIconGlyph.clock: const Rect.fromLTRB(3, 3, 21, 21),
      // 半径 16 の弧のふくらみは、両端の (18, 21)・(3, 6) の内側に収まる。
      AppIconGlyph.phone: const Rect.fromLTRB(3, 4, 20, 21),
      AppIconGlyph.plus: const Rect.fromLTRB(5, 5, 19, 19),
      AppIconGlyph.close: const Rect.fromLTRB(6, 6, 18, 18),
      AppIconGlyph.pencil: const Rect.fromLTRB(4, 5, 19, 20),
      // 上は、中心 (12, 9.5)・半径 7 の弧のいちばん上（9.5 - 7）。
      AppIconGlyph.mapPin: const Rect.fromLTRB(5, 2.5, 19, 21),
      AppIconGlyph.train: const Rect.fromLTRB(5, 3, 19, 21),
      // 下は、車輪の丸（中心の y 17・半径 1.6）のいちばん下。
      AppIconGlyph.car: const Rect.fromLTRB(4, 8, 20, 18.6),
      // 上はレンズの台の 5、下は胴の 19。レンズの丸（中心 (12, 13)・半径 3.5）は内側。
      AppIconGlyph.camera: const Rect.fromLTRB(4, 5, 20, 19),
      // 横の線だけなので、高さは 0。
      AppIconGlyph.minus: const Rect.fromLTRB(5, 12, 19, 12),
    };
    for (final glyph in AppIconGlyph.values) {
      test(glyph.name, () {
        final bounds = pathOf(glyph).getBounds();
        final want = expected[glyph]!;
        expect(bounds.left, closeTo(want.left, 0.02));
        expect(bounds.top, closeTo(want.top, 0.02));
        expect(bounds.right, closeTo(want.right, 0.02));
        expect(bounds.bottom, closeTo(want.bottom, 0.02));
      });
    }
  });

  testWidgets('大きさを渡さないと、IconTheme の大きさになる', (tester) async {
    await pumpComponent(
      tester,
      const IconTheme(
        data: IconThemeData(size: 20, color: AppColors.pd),
        child: Align(
          alignment: Alignment.topLeft,
          child: AppIcon(AppIconGlyph.list),
        ),
      ),
    );

    expect(tester.getSize(find.byType(AppIcon)), const Size(20, 20));
  });

  testWidgets('IconButton の中では、IconButton の大きさと色（押せないときの色）で描く', (
    tester,
  ) async {
    Future<Color?> colorIn({required bool enabled}) async {
      await pumpComponent(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: IconButton(
            iconSize: 20,
            color: AppColors.sub,
            onPressed: enabled ? () {} : null,
            icon: const AppIcon(AppIconGlyph.trash),
          ),
        ),
      );
      // IconButton（ButtonStyleButton）は、アイコンの色を AnimatedTheme で
      // kThemeChangeDuration（200ms）かけて変えるので、変わり終わるまで進める。
      await tester.pumpAndSettle();
      final icon = find.byType(AppIcon);
      expect(tester.getSize(icon), const Size.square(20));
      return IconTheme.of(tester.element(icon)).color;
    }

    expect(await colorIn(enabled: true), AppColors.sub);
    expect(await colorIn(enabled: false), isNot(AppColors.sub));
  });

  for (final glyph in [AppIconGlyph.camera, AppIconGlyph.minus]) {
    testWidgets('${glyph.name} を、渡した大きさ・読み上げの名前と、IconTheme の色の線で描く', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpComponent(
        tester,
        IconTheme(
          data: const IconThemeData(color: AppColors.pd),
          child: Align(
            alignment: Alignment.topLeft,
            child: AppIcon(glyph, size: 30, semanticLabel: glyph.name),
          ),
        ),
      );

      final icon = find.byType(AppIcon);
      expect(tester.getSize(icon), const Size.square(30));
      // IconTheme を読み返すのではなく、AppIcon が実際に描く線の色を確かめる。
      expect(
        tester.renderObject(
          find.descendant(of: icon, matching: find.byType(CustomPaint)),
        ),
        paints..path(color: AppColors.pd),
      );
      expect(find.bySemanticsLabel(glyph.name), findsOneWidget);
      semantics.dispose();
    });
  }

  testWidgets('読み上げ用の名前を渡したときだけ読み上げる', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpComponent(
      tester,
      const Row(
        children: [
          AppIcon(AppIconGlyph.check, semanticLabel: '済み'),
          AppIcon(AppIconGlyph.list),
        ],
      ),
    );

    expect(find.bySemanticsLabel('済み'), findsOneWidget);
    semantics.dispose();
  });
}
