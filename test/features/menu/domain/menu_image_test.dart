import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';

void main() {
  group('MenuImage.fromImageKey', () {
    const expected = {
      'full_body': MenuImage.fullBody,
      'shoulder_neck': MenuImage.shoulderNeck,
      'lower_back': MenuImage.lowerBack,
      'legs': MenuImage.legs,
      'stretch': MenuImage.stretch,
    };

    for (final MapEntry(key: imageKey, value: image) in expected.entries) {
      test('$imageKey は $image の画像になる', () {
        expect(MenuImage.fromImageKey(imageKey), image);
      });
    }

    test('null は既定の画像になる', () {
      expect(MenuImage.fromImageKey(null), MenuImage.fallback);
    });

    test('空文字は既定の画像になる', () {
      expect(MenuImage.fromImageKey(''), MenuImage.fallback);
    });

    test('アプリが知らない値は、例外にせず既定の画像になる', () {
      expect(MenuImage.fromImageKey('neck'), MenuImage.fallback);
    });

    test('大文字・前後の空白が違う値は、知らない値として既定の画像になる', () {
      expect(MenuImage.fromImageKey('FULL_BODY'), MenuImage.fallback);
      expect(MenuImage.fromImageKey(' full_body'), MenuImage.fallback);
    });
  });

  group('MenuImage.selectable', () {
    test('スタッフが選べる画像は、imageKey を持つ 5 種類で、既定の画像を含まない', () {
      expect(
        MenuImage.selectable.map((image) => image.imageKey),
        ['full_body', 'shoulder_neck', 'lower_back', 'legs', 'stretch'],
      );
    });

    test('既定の画像は imageKey を持たない', () {
      expect(MenuImage.fallback.imageKey, isNull);
    });
  });

  test('画像ごとに、別々の同梱の画像のパスを持つ', () {
    final paths = MenuImage.values.map((image) => image.assetPath).toList();

    expect(paths.toSet(), hasLength(MenuImage.values.length));
    expect(paths, everyElement(startsWith('assets/images/menu/')));
  });
}
