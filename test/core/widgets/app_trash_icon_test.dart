import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/widgets/app_trash_icon.dart';

import '../../support/component_host.dart';

void main() {
  testWidgets('IconButton の大きさと色で描く', (tester) async {
    await pumpComponent(
      tester,
      Align(
        alignment: Alignment.topLeft,
        child: IconButton(
          iconSize: 20,
          color: AppColors.sub,
          onPressed: () {},
          icon: const AppTrashIcon(),
        ),
      ),
    );

    final icon = find.byType(AppTrashIcon);
    expect(tester.getSize(icon), const Size.square(20));
    final paint = tester.widget<CustomPaint>(
      find.descendant(of: icon, matching: find.byType(CustomPaint)),
    );
    expect(paint.painter, isNotNull);
    expect(
      IconTheme.of(tester.element(icon)).color,
      AppColors.sub,
    );
  });

  testWidgets('読み上げの名前を付けられる。付けなければ読み上げない', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpComponent(
      tester,
      const Column(
        children: [
          AppTrashIcon(size: 20, semanticLabel: '削除'),
          AppTrashIcon(size: 20),
        ],
      ),
    );

    expect(find.bySemanticsLabel('削除'), findsOneWidget);
    semantics.dispose();
  });
}
