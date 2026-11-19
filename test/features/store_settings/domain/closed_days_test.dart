import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/domain/closed_days.dart';

void main() {
  const today = JstDate(2026, 11, 12);

  group('canAddClosedDate（過去の日付は休業日に追加できない）', () {
    test('今日は追加できる', () {
      expect(canAddClosedDate(today, today: today), true);
    });

    test('昨日は追加できない', () {
      expect(canAddClosedDate(today.addDays(-1), today: today), false);
    });

    test('明日は追加できる', () {
      expect(canAddClosedDate(today.addDays(1), today: today), true);
    });

    test('月・年をまたいでも日付で比べる', () {
      const newYear = JstDate(2027, 1, 1);
      expect(
        canAddClosedDate(const JstDate(2026, 12, 31), today: newYear),
        false,
      );
      expect(canAddClosedDate(newYear, today: newYear), true);
    });
  });

  group('closedDaysTodayOf（「過去」を決める今日の日付）', () {
    test('日本時間で決める（UTC では前日の 15:00 が、日本時間の 0:00）', () {
      expect(
        closedDaysTodayOf(DateTime.utc(2026, 11, 11, 14, 59)),
        const JstDate(2026, 11, 11),
      );
      expect(
        closedDaysTodayOf(DateTime.utc(2026, 11, 11, 15)),
        const JstDate(2026, 11, 12),
      );
    });
  });

  group('sortedClosedDates', () {
    test('早い順に並べる', () {
      expect(
        sortedClosedDates({
          const JstDate(2026, 12, 31),
          const JstDate(2026, 11, 25),
          const JstDate(2026, 12, 30),
        }),
        const [
          JstDate(2026, 11, 25),
          JstDate(2026, 12, 30),
          JstDate(2026, 12, 31),
        ],
      );
    });
  });
}
