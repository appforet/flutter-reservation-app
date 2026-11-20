import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/reservation_day_range.dart';

void main() {
  /// 日本時間 2026-11-12（木）の範囲。
  final range = ReservationDayRange.of(const JstDate(2026, 11, 12));

  test('始まりは日本時間のその日の 0:00、終わりは翌日の 0:00（UTC では前の日の 15:00）', () {
    expect(range.start, DateTime.utc(2026, 11, 11, 15));
    expect(range.end, DateTime.utc(2026, 11, 12, 15));
  });

  test('日本時間の 0:00 ちょうどに始まる予約は、その日に入る', () {
    expect(
      range.contains(DateTime.parse('2026-11-12T00:00:00+09:00')),
      isTrue,
    );
  });

  test('翌日の 0:00 ちょうどに始まる予約は、その日に入らない', () {
    expect(
      range.contains(DateTime.parse('2026-11-13T00:00:00+09:00')),
      isFalse,
    );
  });

  test('日本時間の 0:00〜9:00（UTC では前の日）に始まる予約も、日本時間の日付の日に入る', () {
    final early = DateTime.parse('2026-11-12T08:30:00+09:00');

    expect(range.contains(early), isTrue);
    expect(
      ReservationDayRange.of(const JstDate(2026, 11, 11)).contains(early),
      isFalse,
    );
  });

  test('前の日の 23:59 に始まる予約は、その日に入らない', () {
    expect(
      range.contains(DateTime.parse('2026-11-11T23:59:00+09:00')),
      isFalse,
    );
  });
}
