import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';

void main() {
  group('予約に写すお客さんのお名前', () {
    test('100 文字までは、そのまま写す', () {
      expect(customerNameOf('ゲスト-A1B2'), 'ゲスト-A1B2');
      expect(customerNameOf('あ' * 100), 'あ' * 100);
    });

    test('100 文字を超える表示名は、100 文字に切り詰める（ルールで拒否されないように）', () {
      expect(customerNameOf('あ' * 101), 'あ' * 100);
    });

    test('2 単位の文字（「𠮷」・絵文字）の途中では切らない', () {
      final name = '${'あ' * 99}𠮷';
      expect(customerNameOf(name), 'あ' * 99);
      expect(customerNameOf('😀' * 51), '😀' * 50);
    });

    test('表示名がなければ空にする', () {
      expect(customerNameOf(null), '');
    });
  });
}
