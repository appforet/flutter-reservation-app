import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/booking_week.dart';

void main() {
  // 今日は 2026-11-19（木）。期間は 11-20〜12-19。
  final period = BookingPeriod.from(const JstDate(2026, 11, 19));

  group('週の区切り（翌日を 1 日目として 7 日ずつ）', () {
    test('最初の週は翌日から 7 日（当日は入らない）', () {
      final week = BookingWeek.first(period);
      expect(week.dates, [
        for (var i = 0; i < 7; i++) const JstDate(2026, 11, 20).addDays(i),
      ]);
      expect(week.dates, isNot(contains(const JstDate(2026, 11, 19))));
    });

    test('次の週・前の週で 7 日ずつ動く', () {
      final second = BookingWeek.first(period).next;
      expect(second.dates.first, const JstDate(2026, 11, 27));
      expect(second.previous.dates.first, const JstDate(2026, 11, 20));
    });

    test('最初の週では「前の週へ」を押せず、「次の週へ」を押せる', () {
      final week = BookingWeek.first(period);
      expect(week.hasPrevious, isFalse);
      expect(week.hasNext, isTrue);
    });

    test('30 日後を含む週（5 週目）では「次の週へ」を押せない', () {
      var week = BookingWeek.first(period);
      for (var i = 0; i < 4; i++) {
        week = week.next;
      }
      expect(week.dates.first, const JstDate(2026, 12, 18));
      expect(week.dates, contains(period.last));
      expect(week.hasNext, isFalse);
      expect(week.hasPrevious, isTrue);
    });

    test('4 週目では、次の週に期間内の日があるので「次の週へ」を押せる', () {
      var week = BookingWeek.first(period);
      for (var i = 0; i < 3; i++) {
        week = week.next;
      }
      expect(week.dates.last, const JstDate(2026, 12, 17));
      expect(week.hasNext, isTrue);
    });

    test('指定した日を含む週を開ける', () {
      expect(
        BookingWeek.containing(period, const JstDate(2026, 11, 26)).dates.first,
        const JstDate(2026, 11, 20),
      );
      expect(
        BookingWeek.containing(period, const JstDate(2026, 11, 27)).dates.first,
        const JstDate(2026, 11, 27),
      );
      expect(
        BookingWeek.containing(period, const JstDate(2026, 12, 19)).dates.first,
        const JstDate(2026, 12, 18),
      );
    });

    test('期間の外の日を指定したときは、いちばん近い端の週を開く', () {
      expect(
        BookingWeek.containing(period, const JstDate(2026, 11, 19)),
        BookingWeek.first(period),
      );
      expect(
        BookingWeek.containing(period, const JstDate(2027, 1, 1)).dates.first,
        const JstDate(2026, 12, 18),
      );
    });
  });

  group('表の上の年月', () {
    test('7 日が同じ月なら、その年月だけ', () {
      final range = BookingWeek.first(
        BookingPeriod.from(const JstDate(2026, 11, 12)),
      ).yearMonth;
      expect(
        range,
        const YearMonthRange(
          startYear: 2026,
          startMonth: 11,
          endYear: 2026,
          endMonth: 11,
        ),
      );
      expect(range.spansMonths, isFalse);
    });

    test('月をまたぐとき（2026年11月〜12月）', () {
      // 今日が 11-12 なら、3 週目は 11-27〜12-03。
      final range = BookingWeek.first(
        BookingPeriod.from(const JstDate(2026, 11, 12)),
      ).next.next.yearMonth;
      expect(
        range,
        const YearMonthRange(
          startYear: 2026,
          startMonth: 11,
          endYear: 2026,
          endMonth: 12,
        ),
      );
      expect(range.spansMonths, isTrue);
      expect(range.spansYears, isFalse);
    });

    test('年をまたぐとき（2026年12月〜2027年1月）', () {
      // 今日が 12-25 なら、最初の週は 12-26〜2027-01-01。
      final range = BookingWeek.first(
        BookingPeriod.from(const JstDate(2026, 12, 25)),
      ).yearMonth;
      expect(
        range,
        const YearMonthRange(
          startYear: 2026,
          startMonth: 12,
          endYear: 2027,
          endMonth: 1,
        ),
      );
      expect(range.spansYears, isTrue);
    });
  });
}
