import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/auth/domain/guest_name.dart';

import '../../../support/sequence_random.dart';

void main() {
  test('ゲスト- に続けて、乱数で選んだ英数字 4 桁を付ける', () {
    // 英大文字 26 字と数字 10 字の順に並べた 36 字から選ぶ。
    final name = generateGuestName(SequenceRandom([0, 27, 1, 28]));

    expect(name, 'ゲスト-A1B2');
  });

  test('どの乱数でも、ゲスト- と英大文字・数字 4 桁の形になる', () {
    final random = Random(42);
    for (var i = 0; i < 100; i++) {
      expect(generateGuestName(random), matches(RegExp(r'^ゲスト-[A-Z0-9]{4}$')));
    }
  });
}
