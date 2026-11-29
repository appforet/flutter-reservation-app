import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/booking_week.dart';

void main() {
  // 今日は 2026-11-19（木）。当日予約を受け付けないので、期間は 11-20〜12-19。
  // 表は今日（11-19）から出す。
  final period = BookingPeriod.at(
    const JstDate(2026, 11, 19).at(const JstTime(9, 0)),
    daysAhead: 30,
    sameDayCutoffHours: null,
  );

  group('週の区切り（今日を 1 日目として 7 日ずつ）', () {
    test('当日予約を受け付けないときも、最初の週は今日から 7 日', () {
      final week = BookingWeek.first(period);
      expect(week.dates, [
        for (var i = 0; i < 7; i++) const JstDate(2026, 11, 19).addDays(i),
      ]);
      // 予約できる最初の日は、変わらず翌日。
      expect(period.first, const JstDate(2026, 11, 20));
    });

    test('当日予約を受け付けるときも、最初の週は今日から 7 日', () {
      final sameDay = BookingPeriod.at(
        const JstDate(2026, 11, 19).at(const JstTime(9, 0)),
        daysAhead: 30,
        sameDayCutoffHours: 2,
      );
      expect(
        BookingWeek.first(sameDay).dates.first,
        const JstDate(2026, 11, 19),
      );
    });

    test('次の週・前の週で 7 日ずつ動く', () {
      final second = BookingWeek.first(period).next;
      expect(second.dates.first, const JstDate(2026, 11, 26));
      expect(second.previous.dates.first, const JstDate(2026, 11, 19));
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
      expect(week.dates.first, const JstDate(2026, 12, 17));
      expect(week.dates, contains(period.last));
      expect(week.hasNext, isFalse);
      expect(week.hasPrevious, isTrue);
    });

    test('4 週目では、次の週に期間内の日があるので「次の週へ」を押せる', () {
      var week = BookingWeek.first(period);
      for (var i = 0; i < 3; i++) {
        week = week.next;
      }
      expect(week.dates.last, const JstDate(2026, 12, 16));
      expect(week.hasNext, isTrue);
    });

    test('指定した日を含む週を開ける', () {
      expect(
        BookingWeek.containing(period, const JstDate(2026, 11, 25)).dates.first,
        const JstDate(2026, 11, 19),
      );
      expect(
        BookingWeek.containing(period, const JstDate(2026, 11, 26)).dates.first,
        const JstDate(2026, 11, 26),
      );
      expect(
        BookingWeek.containing(period, const JstDate(2026, 12, 19)).dates.first,
        const JstDate(2026, 12, 17),
      );
    });

    test('表の外の日を指定したときは、いちばん近い端の週を開く', () {
      expect(
        BookingWeek.containing(period, const JstDate(2026, 11, 18)),
        BookingWeek.first(period),
      );
      expect(
        BookingWeek.containing(period, const JstDate(2027, 1, 1)).dates.first,
        const JstDate(2026, 12, 17),
      );
    });
  });

  test('番号で週を決める（期間の外の番号は、いちばん近い端の週）', () {
    expect(BookingWeek.at(period, 1), BookingWeek.first(period).next);
    expect(BookingWeek.at(period, -1), BookingWeek.first(period));
    expect(BookingWeek.at(period, 99), BookingWeek.last(period));
  });

  test('表に出すいちばん最後の日は、最後の週の 7 日目', () {
    expect(
      BookingWeek.lastShownDateOf(period.shownRange),
      const JstDate(2026, 12, 23),
    );
  });
}
