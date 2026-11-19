import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/random/random.dart';

void main() {
  test('乱数は既定で 1 つの実装を使い回す', () {
    final container = ProviderContainer.test();

    expect(
      container.read(randomProvider),
      same(container.read(randomProvider)),
    );
  });

  test('乱数はテストで固定の実装に差し替えられる', () {
    final fixed = Random(1);
    final container = ProviderContainer.test(
      overrides: [randomProvider.overrideWithValue(fixed)],
    );

    expect(container.read(randomProvider), same(fixed));
  });
}
