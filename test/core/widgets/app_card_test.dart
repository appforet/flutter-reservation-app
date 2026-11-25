import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/widgets/app_card.dart';

import '../../support/component_host.dart';

Material _materialOf(WidgetTester tester) => tester.widget<Material>(
  find.descendant(of: find.byType(AppCard), matching: find.byType(Material)),
);

void main() {
  testWidgets('白の地・line の枠線・角丸 16 で中身を出す', (tester) async {
    await pumpComponent(tester, const AppCard(child: Text('全身整体コース')));

    expect(find.text('全身整体コース'), findsOneWidget);
    final material = _materialOf(tester);
    expect(material.color, AppColors.surface);
    expect(
      material.shape,
      const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        side: BorderSide(color: AppColors.line),
      ),
    );
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('薄い緑の種類は、soft の地で枠線なし', (tester) async {
    await pumpComponent(
      tester,
      const AppCard(tone: AppCardTone.soft, child: Text('ご予約中')),
    );

    final material = _materialOf(tester);
    expect(material.color, AppColors.soft);
    expect(
      material.shape,
      const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
    );
  });

  testWidgets('押す処理を渡すと、押せる', (tester) async {
    var taps = 0;
    await pumpComponent(
      tester,
      AppCard(onTap: () => taps++, child: const Text('予約の詳細')),
    );

    await tester.tap(find.text('予約の詳細'));
    expect(taps, 1);
  });
}
