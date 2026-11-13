import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';

class _FixedClock implements Clock {
  const _FixedClock(this._now);

  final DateTime _now;

  @override
  DateTime now() => _now;
}

void main() {
  test('時計は既定で現在時刻を返す', () {
    final container = ProviderContainer.test();
    final before = DateTime.now();

    final now = container.read(clockProvider).now();

    expect(now.isBefore(before), isFalse);
    expect(now.isAfter(DateTime.now()), isFalse);
  });

  test('時計はテストで固定の時刻に差し替えられる', () {
    final fixed = DateTime.utc(2026, 11, 12, 1);
    final container = ProviderContainer.test(
      overrides: [clockProvider.overrideWithValue(_FixedClock(fixed))],
    );

    expect(container.read(clockProvider).now(), fixed);
  });
}
