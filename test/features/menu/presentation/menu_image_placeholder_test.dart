import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_placeholder.dart';

import '../../../support/component_host.dart';

void main() {
  testWidgets('小さい枠は、soft の地に 20 のアイコンと 10px の「画像」を出す', (tester) async {
    await pumpComponent(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        child: MenuImagePlaceholder(width: 56, height: 56),
      ),
    );

    expect(
      tester.getSize(find.byType(MenuImagePlaceholder)),
      const Size.square(56),
    );
    final box =
        tester
                .widget<Container>(
                  find.descendant(
                    of: find.byType(MenuImagePlaceholder),
                    matching: find.byType(Container),
                  ),
                )
                .decoration!
            as BoxDecoration;
    expect(box.color, AppColors.soft);
    expect(tester.widget<AppIcon>(find.byType(AppIcon)).size, 20);
    expect(
      tester.widget<AppIcon>(find.byType(AppIcon)).glyph,
      AppIconGlyph.image,
    );
    final label = tester.widget<Text>(find.text('画像'));
    expect(label.style?.fontSize, 10);
    expect(label.style?.color, AppColors.pd);
  });

  testWidgets('大きい枠は、26 のアイコンと 12px の「メニュー画像」を出す。高さを渡さなければ横 4: 縦 3', (
    tester,
  ) async {
    await pumpComponent(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        child: MenuImagePlaceholder(
          width: 112,
          size: MenuImagePlaceholderSize.large,
        ),
      ),
    );

    expect(
      tester.getSize(find.byType(MenuImagePlaceholder)),
      const Size(112, 84),
    );
    expect(tester.widget<AppIcon>(find.byType(AppIcon)).size, 26);
    expect(tester.widget<Text>(find.text('メニュー画像')).style?.fontSize, 12);
  });

  testWidgets('飾りなので読み上げない', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpComponent(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        child: MenuImagePlaceholder(width: 56, height: 56),
      ),
    );

    expect(find.bySemanticsLabel('画像'), findsNothing);
    semantics.dispose();
  });

  testWidgets('文字の大きさ 2.0 でも、56×56 の枠からはみ出さない', (tester) async {
    await pumpComponent(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        child: MenuImagePlaceholder(width: 56, height: 56),
      ),
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(MenuImagePlaceholder)),
      const Size.square(56),
    );
  });
}
