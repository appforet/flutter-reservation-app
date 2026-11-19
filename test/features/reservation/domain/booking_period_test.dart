import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';

void main() {
  group('予約できる期間（翌日〜今日の 30 日後）', () {
    final period = BookingPeriod.from(const JstDate(2026, 11, 19));

    test('当日は入らず、翌日は入る', () {
      expect(period.contains(const JstDate(2026, 11, 19)), isFalse);
      expect(period.contains(const JstDate(2026, 11, 20)), isTrue);
      expect(period.first, const JstDate(2026, 11, 20));
    });

    test('30 日後ちょうどの日は入り、31 日後の日は入らない', () {
      expect(period.contains(const JstDate(2026, 12, 19)), isTrue);
      expect(period.contains(const JstDate(2026, 12, 20)), isFalse);
      expect(period.last, const JstDate(2026, 12, 19));
    });

    test('期間の日付を順に並べる（30 日）', () {
      expect(period.dates, hasLength(30));
      expect(period.dates.first, period.first);
      expect(period.dates.last, period.last);
    });

    test('今日は、現在時刻の日本時間の日付で決まる（端末のタイムゾーンに依存しない）', () {
      // 日本時間 2026-11-20 0:00 は UTC では 11-19 15:00。
      final now = DateTime.utc(2026, 11, 19, 15);
      expect(BookingPeriod.at(now).first, const JstDate(2026, 11, 21));
      expect(
        BookingPeriod.at(now.toLocal()).first,
        const JstDate(2026, 11, 21),
      );
      expect(
        BookingPeriod.at(DateTime.utc(2026, 11, 19, 14, 59)).first,
        const JstDate(2026, 11, 20),
      );
    });
  });
}
