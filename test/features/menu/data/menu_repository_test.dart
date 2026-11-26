import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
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
  test('公開中のメニューだけを、順を保って残す（お客さんに出すもの）', () {
    final menus = menusFromFirestore([
      (id: 'a', data: _menu('A')),
      (id: 'b', data: _menu('B', isPublished: false)),
      (id: 'c', data: _menu('C')),
    ]);
    expect([for (final menu in publishedMenusOf(menus)) menu.id], ['a', 'c']);
  });

  test('前の版の imageKey（文字列でないものも）が付いていても、読める（#99 で読まなくなった）', () {
    final menus = menusFromFirestore([
      (id: 'known', data: _menu('A', imageKey: 'legs')),
      (id: 'number', data: _menu('B', imageKey: 3)),
      (id: 'none', data: _menu('C')),
    ]);
    expect([for (final menu in menus) menu.id], ['known', 'number', 'none']);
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
    final menus = menusFromFirestore([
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
    );

    test('ルールが許す項目だけを書く（createdAt は作成のときだけ足す）', () {
      expect(menuToFirestore(input), {
        'name': '全身整体',
        'durationMinutes': 90,
        'priceYen': 8500,
        'isPublished': false,
      });
    });
  });

  group('menuToFirestoreReplacing（保存済みのメニューを丸ごと書き換える）', () {
    final createdAt = Timestamp.fromDate(DateTime.utc(2026));
    const input = MenuInput(
      name: '全身整体',
      durationMinutes: 60,
      priceYen: 6000,
      isPublished: true,
    );

    test('createdAt は保存済みの値を書き、ルールが許さない項目は書かない', () {
      final data = menuToFirestoreReplacing(input, {
        ..._menu('古い名前'),
        'createdAt': createdAt,
        'note': '開発者が直接書いた項目',
      });
      expect(data, {
        'name': '全身整体',
        'durationMinutes': 60,
        'priceYen': 6000,
        'isPublished': true,
        'createdAt': createdAt,
      });
    });

    test('前の版の imageKey は書かない（保存すると消える。#99）', () {
      final data = menuToFirestoreReplacing(input, {
        ..._menu('A', imageKey: 'legs'),
        'createdAt': createdAt,
      });
      expect(data.containsKey('imageKey'), isFalse);
    });

    test('createdAt が日時でなければ、書き込む前に失敗にする（ログアウトさせない）', () {
      expect(
        () => menuToFirestoreReplacing(input, {
          ..._menu('A'),
          'createdAt': '2026-01-01',
        }),
        throwsA(isA<WriteNetworkException>()),
      );
    });
  });
}
