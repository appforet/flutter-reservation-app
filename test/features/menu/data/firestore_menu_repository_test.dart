import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/menu/data/firestore_menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';
import 'package:reservation_app/features/menu/domain/menu_input.dart';

Map<String, Object?> _menu(
  String name, {
  bool isPublished = true,
  Object? imageKey,
}) => {
  'name': name,
  'durationMinutes': 60,
  'priceYen': 6000,
  'isPublished': isPublished,
  'createdAt': DateTime.utc(2026),
  'imageKey': ?imageKey,
};

void main() {
  test('公開中のメニューだけを、読んだ順（追加した順）のまま残す', () {
    final menus = publishedMenusFromFirestore([
      (id: 'a', data: _menu('A')),
      (id: 'b', data: _menu('B', isPublished: false)),
      (id: 'c', data: _menu('C')),
    ]);
    expect([for (final menu in menus) menu.id], ['a', 'c']);
  });

  test('imageKey がない・知らない値・文字列でないメニューは、既定の画像になる', () {
    final menus = publishedMenusFromFirestore([
      (id: 'known', data: _menu('A', imageKey: 'legs')),
      (id: 'none', data: _menu('B')),
      (id: 'unknown', data: _menu('C', imageKey: 'neck_v2')),
      (id: 'number', data: _menu('D', imageKey: 3)),
    ]);
    expect(
      [for (final menu in menus) menu.image],
      [
        MenuImage.legs,
        MenuImage.fallback,
        MenuImage.fallback,
        MenuImage.fallback,
      ],
    );
  });

  test('項目を Menu に写す', () {
    final menu = menuFromFirestore('zenshin-60', _menu('全身整体'))!;
    expect(menu.name, '全身整体');
    expect(menu.durationMinutes, 60);
    expect(menu.priceYen, 6000);
    expect(menu.isPublished, isTrue);
  });

  test('項目の足りないメニューや型の違うメニューは外し、ほかのメニューは出す', () {
    final invalid = <String>[];
    final menus = publishedMenusFromFirestore([
      (id: 'a', data: _menu('A')),
      (id: 'no-price', data: {..._menu('B')}..remove('priceYen')),
      (id: 'bad-name', data: {..._menu('C'), 'name': 3}),
      (id: 'd', data: _menu('D')),
    ], onInvalid: invalid.add);

    expect([for (final menu in menus) menu.id], ['a', 'd']);
    expect(invalid, hasLength(2));
  });

  test('スタッフ向けには、非公開のものも含めて、読んだ順（追加した順）のまま出す', () {
    final invalid = <String>[];
    final menus = menusFromFirestore([
      (id: 'a', data: _menu('A')),
      (id: 'b', data: _menu('B', isPublished: false)),
      (id: 'bad', data: {..._menu('C'), 'name': 3}),
      (id: 'c', data: _menu('C')),
    ], onInvalid: invalid.add);
    expect([for (final menu in menus) menu.id], ['a', 'b', 'c']);
    expect(menus[1].isPublished, isFalse);
    expect(invalid, hasLength(1));
  });

  group('menuToFirestore', () {
    const input = MenuInput(
      name: '全身整体',
      durationMinutes: 90,
      priceYen: 8500,
      isPublished: false,
      image: MenuImage.lowerBack,
    );

    test('ルールが許す項目だけを書く（createdAt は作成のときだけ足す）', () {
      expect(menuToFirestore(input), {
        'name': '全身整体',
        'durationMinutes': 90,
        'priceYen': 8500,
        'isPublished': false,
        'imageKey': 'lower_back',
      });
    });

    test('画像を選んでいなければ、imageKey を書かない（#33 要件 21）', () {
      final data = menuToFirestore(input.copyWith(image: null));
      expect(data.containsKey('imageKey'), isFalse);
    });
  });
}
