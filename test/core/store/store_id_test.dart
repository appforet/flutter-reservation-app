import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/store/store_id.dart';

void main() {
  test('storeId は固定の 1 件の値を返す', () {
    final container = ProviderContainer.test();

    expect(container.read(storeIdProvider), 'demo-store');
  });

  test('storeId はテストで差し替えられる', () {
    final container = ProviderContainer.test(
      overrides: [storeIdProvider.overrideWithValue('test-store')],
    );

    expect(container.read(storeIdProvider), 'test-store');
  });
}
