import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/widgets/app_logo.dart';

import '../../support/component_host.dart';

void main() {
  testWidgets('渡した大きさの正方形で描き、読み上げでは読まない', (tester) async {
    final semantics = tester.ensureSemantics();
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
    expect(
      find.descendant(of: logo, matching: find.byType(ExcludeSemantics)),
      findsOneWidget,
    );
    semantics.dispose();
  });
}
