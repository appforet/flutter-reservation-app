import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_view.dart';

void main() {
  Future<void> pumpImage(WidgetTester tester, MenuImage image) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(child: MenuImageView(image: image, width: 160)),
      ),
    );
    // 同梱の画像の読み込み（非同期）を終わらせる。
    await tester.runAsync(() async {
      final element = tester.element(find.byType(Image));
      await precacheImage(AssetImage(image.assetPath), element);
    });
    await tester.pump();
  }

  for (final image in MenuImage.values) {
    testWidgets('$image の同梱の画像を表示できる', (tester) async {
      await pumpImage(tester, image);

      final widget = tester.widget<Image>(find.byType(Image));
      expect(widget.image, AssetImage(image.assetPath));
      // 読み込みに失敗すると errorBuilder の表示に切り替わる。
      expect(find.byKey(MenuImageView.errorKey), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('横 4: 縦 3 の大きさで、角を丸めて表示する', (tester) async {
    await pumpImage(tester, MenuImage.fullBody);

    expect(tester.getSize(find.byType(MenuImageView)), const Size(160, 120));
    expect(find.byType(ClipRRect), findsOneWidget);
  });

  testWidgets('画面の読み上げでは、画像を飾りとして扱う', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpImage(tester, MenuImage.legs);

    expect(
      find.bySemanticsLabel(RegExp('.')),
      findsNothing,
      reason: 'メニュー名は各画面が文字で出すので、画像には読み上げの名前を付けない',
    );
    semantics.dispose();
  });
}
