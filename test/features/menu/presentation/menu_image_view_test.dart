import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_view.dart';

void main() {
  /// [child] を表示し、同梱の画像の読み込み（非同期）を終わらせる。
  Future<void> pumpAndLoad(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
    await tester.runAsync(() async {
      final element = tester.element(find.byType(Image));
      final provider = tester.widget<Image>(find.byType(Image)).image;
      await precacheImage(provider, element);
    });
    await tester.pump();
  }

  Future<void> pumpImage(WidgetTester tester, MenuImage image) => pumpAndLoad(
    tester,
    Center(child: MenuImageView(image: image, width: 160)),
  );

  Size viewSize(WidgetTester tester) =>
      tester.getSize(find.byType(MenuImageView));

  for (final image in MenuImage.values) {
    testWidgets('$image の同梱の画像を表示できる', (tester) async {
      await pumpImage(tester, image);

      final provider = tester.widget<Image>(find.byType(Image)).image;
      expect(provider, isA<ResizeImage>());
      expect(
        (provider as ResizeImage).imageProvider,
        AssetImage(image.assetPath),
      );
      // 読み込みに失敗すると errorBuilder の表示に切り替わる。
      expect(find.byKey(MenuImageView.errorKey), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('横 4: 縦 3 の大きさで、角を丸めて表示する', (tester) async {
    await pumpImage(tester, MenuImage.fullBody);

    expect(viewSize(tester), const Size(160, 120));
    expect(find.byType(ClipRRect), findsOneWidget);
  });

  testWidgets('表示する幅と画面の密度に合わせた大きさで読み込む', (tester) async {
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpImage(tester, MenuImage.fullBody);

    final provider =
        tester.widget<Image>(find.byType(Image)).image as ResizeImage;
    expect(provider.width, 480);
  });

  group('width を渡さないとき', () {
    testWidgets('親が幅を決めるなら、その幅いっぱいに広げる', (tester) async {
      await pumpAndLoad(
        tester,
        const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            child: MenuImageView(image: MenuImage.legs),
          ),
        ),
      );

      expect(viewSize(tester), const Size(300, 225));
    });

    testWidgets('幅も高さも決まらない場所では、既定の幅で表示し、エラーにならない', (tester) async {
      await pumpAndLoad(
        tester,
        const SingleChildScrollView(
          child: Row(children: [MenuImageView(image: MenuImage.legs)]),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(
        viewSize(tester),
        const Size(
          MenuImageView.defaultWidth,
          MenuImageView.defaultWidth / MenuImageView.aspectRatio,
        ),
      );
    });

    testWidgets('高さだけが決まる Row の中では、高さに収まるよう比を保って縮める', (tester) async {
      await pumpAndLoad(
        tester,
        const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            height: 60,
            child: Row(children: [MenuImageView(image: MenuImage.legs)]),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(viewSize(tester), const Size(80, 60));
    });
  });

  testWidgets('width が親の幅より大きいときは、親の幅に収める', (tester) async {
    await pumpAndLoad(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 200,
          child: MenuImageView(image: MenuImage.legs, width: 400),
        ),
      ),
    );

    expect(viewSize(tester), const Size(200, 150));
  });

  testWidgets('width を渡しても、高さだけが決まる Row の中では比を保って高さに収める', (tester) async {
    await pumpAndLoad(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [MenuImageView(image: MenuImage.legs, width: 160)],
          ),
        ),
      ),
    );

    expect(viewSize(tester), const Size(80, 60));
  });

  testWidgets(
    'width を渡せば、中身の大きさを先に問い合わせる AlertDialog の中にも置ける',
    (tester) async {
      await pumpAndLoad(
        tester,
        const AlertDialog(
          content: MenuImageView(image: MenuImage.legs, width: 160),
        ),
      );

      expect(tester.takeException(), isNull);
      // AlertDialog は中身をダイアログの幅まで引き伸ばすので、幅は 160 にならない。
      // 縦横の比が保たれていることを確かめる。
      final size = viewSize(tester);
      expect(
        size.width / size.height,
        closeTo(MenuImageView.aspectRatio, 1e-9),
      );
    },
  );

  testWidgets('画面の読み上げでは、画像を飾りとして扱い、画像の要素を作らない', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpImage(tester, MenuImage.legs);

    expect(
      find.semantics.byPredicate(
        (node) => node.getSemanticsData().flagsCollection.isImage,
      ),
      findsNothing,
      reason: 'メニュー名は各画面が文字で出すので、画像を読み上げの対象にしない',
    );
    semantics.dispose();
  });
}
