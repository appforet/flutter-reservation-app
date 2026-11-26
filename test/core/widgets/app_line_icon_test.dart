import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/widgets/app_line_icon.dart';

void main() {
  test('線の太さと枠は、デザイン案の SVG と同じ（stroke-width 1.8、viewBox 24）', () {
    expect(AppLineIcon.strokeWidth, 1.8);
    expect(AppLineIcon.viewBoxSize, 24);
  });

  testWidgets('渡した大きさで描き、読み上げには出さない', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const Center(
        child: AppLineIcon(
          AppLineIconShape.person,
          size: 32,
          color: Color(0xFF000000),
        ),
      ),
    );

    expect(tester.getSize(find.byType(AppLineIcon)), const Size.square(32));
    expect(
      find.descendant(
        of: find.byType(AppLineIcon),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('.')), findsNothing);
    semantics.dispose();
  });

  testWidgets('目と斜めの線の目は、形ごとに描き直す', (tester) async {
    Future<CustomPainter> painterOf(AppLineIconShape shape) async {
      await tester.pumpWidget(
        Center(
          child: AppLineIcon(shape, size: 22, color: const Color(0xFF000000)),
        ),
      );
      return tester
          .widget<CustomPaint>(
            find.descendant(
              of: find.byType(AppLineIcon),
              matching: find.byType(CustomPaint),
            ),
          )
          .painter!;
    }

    final eye = await painterOf(AppLineIconShape.eye);
    final eyeOff = await painterOf(AppLineIconShape.eyeOff);
    expect(eyeOff.shouldRepaint(eye), isTrue);
    expect(tester.getSize(find.byType(AppLineIcon)), const Size.square(22));
  });
}
