import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/widgets/app_logo.dart';

import '../../support/component_host.dart';

void main() {
  testWidgets('渡した大きさの正方形で描く', (tester) async {
    await pumpComponent(
      tester,
      const Align(alignment: Alignment.topLeft, child: AppLogo(size: 36)),
    );

    final logo = find.byType(AppLogo);
    expect(tester.getSize(logo), const Size.square(36));
    expect(
      find.descendant(of: logo, matching: find.byType(CustomPaint)),
      findsOneWidget,
    );
  });

  testWidgets('読み上げでは読まない（飾り）', (tester) async {
    final semantics = tester.ensureSemantics();
    const container = Key('container');
    await pumpComponent(
      tester,
      Align(
        alignment: Alignment.topLeft,
        child: Semantics(
          key: container,
          container: true,
          child: const AppLogo(size: 36),
        ),
      ),
    );

    // ロゴを包む読み上げの単位に、名前も、子の読み上げの単位もない。
    final node = tester.getSemantics(find.byKey(container));
    expect(node.label, isEmpty);
    expect(node.childrenCount, 0);
    semantics.dispose();
  });
}
