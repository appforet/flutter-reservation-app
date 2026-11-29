import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';

/// 日本時間の [iso]（`2026-11-19T13:10`）の時刻。
DateTime _jst(String iso) => DateTime.parse('$iso:00+09:00');

void main() {
  group('当日予約を受け付けない（既定、翌日〜今日の 30 日後）', () {
    final period = BookingPeriod.at(
      _jst('2026-11-19T13:10'),
      daysAhead: 30,
      sameDayCutoffHours: null,
    );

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

    test('今日の予約枠は、締切によらず予約できない', () {
      expect(period.acceptsStartAt(_jst('2026-11-19T18:30')), isFalse);
      expect(period.acceptsStartAt(_jst('2026-11-20T10:00')), isTrue);
    });
  });

  group('表に出す日（当日予約を受け付けないときも今日から）', () {
    test('受け付けないときは、表は今日からだが、予約できる期間は翌日から', () {
      final period = BookingPeriod.at(
        _jst('2026-11-19T13:10'),
        daysAhead: 30,
        sameDayCutoffHours: null,
      );

      expect(period.shownFirst, const JstDate(2026, 11, 19));
      expect(period.shownRange, (
        first: const JstDate(2026, 11, 19),
        last: const JstDate(2026, 12, 19),
      ));
      expect(period.range, (
        first: const JstDate(2026, 11, 20),
        last: const JstDate(2026, 12, 19),
      ));
    });

    test('受け付けないときは、今日だけがお電話の日', () {
      final period = BookingPeriod.at(
        _jst('2026-11-19T13:10'),
        daysAhead: 30,
        sameDayCutoffHours: null,
      );

      expect(period.isCallOnlyDay(const JstDate(2026, 11, 19)), isTrue);
      expect(period.isCallOnlyDay(const JstDate(2026, 11, 20)), isFalse);
      expect(period.isCallOnlyDay(const JstDate(2026, 11, 18)), isFalse);
    });

    test('受け付けるときは、表も期間も今日からで、お電話の日はない', () {
      final period = BookingPeriod.at(
        _jst('2026-11-19T13:10'),
        daysAhead: 30,
        sameDayCutoffHours: 2,
      );

      expect(period.shownFirst, const JstDate(2026, 11, 19));
      expect(period.shownRange, period.range);
      expect(period.isCallOnlyDay(const JstDate(2026, 11, 19)), isFalse);
    });
  });

  group('予約を受け付ける期間の最後の日（#112 要件 9、テスト方針 1）', () {
    for (final (daysAhead, last) in [
      (14, const JstDate(2026, 12, 3)),
      (30, const JstDate(2026, 12, 19)),
      (60, const JstDate(2027, 1, 18)),
      (90, const JstDate(2027, 2, 17)),
    ]) {
      test('$daysAhead 日なら、最後の日は $last で、その翌日は入らない', () {
        final period = BookingPeriod.at(
          _jst('2026-11-19T13:10'),
          daysAhead: daysAhead,
          sameDayCutoffHours: null,
        );

        expect(period.last, last);
        expect(period.contains(last), isTrue);
        expect(period.contains(last.addDays(1)), isFalse);
        expect(period.acceptsStartAt(last.at(const JstTime(18, 30))), isTrue);
        expect(
          period.acceptsStartAt(last.addDays(1).at(const JstTime(10, 0))),
          isFalse,
        );
      });
    }
  });

  group('当日予約の締切（#112 要件 10、テスト方針 1）', () {
    test('受け付けるときは、今日から期間に入る', () {
      final period = BookingPeriod.at(
        _jst('2026-11-19T13:10'),
        daysAhead: 30,
        sameDayCutoffHours: 3,
      );

      expect(period.first, const JstDate(2026, 11, 19));
      expect(period.contains(const JstDate(2026, 11, 19)), isTrue);
      expect(period.dates, hasLength(31));
    });

    test('「開始3時間前」で今が 13:10 なら、16:30 は予約でき、16:00 はできない（要件 10 の例）', () {
      final period = BookingPeriod.at(
        _jst('2026-11-19T13:10'),
        daysAhead: 30,
        sameDayCutoffHours: 3,
      );

      expect(period.acceptsStartAt(_jst('2026-11-19T16:30')), isTrue);
      expect(period.acceptsStartAt(_jst('2026-11-19T16:00')), isFalse);
    });

    for (final hours in [1, 2, 3, 6]) {
      group('開始$hours時間前', () {
        // 今日の 18:00 の予約枠。締切は 18:00 の $hours 時間前。
        final start = _jst('2026-11-19T18:00');
        final cutoff = start.subtract(Duration(hours: hours));
        bool acceptsAt(DateTime now) => BookingPeriod.at(
          now,
          daysAhead: 30,
          sameDayCutoffHours: hours,
        ).acceptsStartAt(start);

        test('締切の 1 分前なら予約できる', () {
          expect(
            acceptsAt(cutoff.subtract(const Duration(minutes: 1))),
            isTrue,
          );
        });

        test('締切ちょうど（開始が「今＋$hours時間」と同じ）からは予約できない', () {
          expect(acceptsAt(cutoff), isFalse);
        });

        test('締切の 1 分後は予約できない', () {
          expect(acceptsAt(cutoff.add(const Duration(minutes: 1))), isFalse);
        });
      });
    }

    test('締切は今日の予約枠だけにかかり、明日の予約枠は時刻によらず予約できる', () {
      final period = BookingPeriod.at(
        _jst('2026-11-19T23:00'),
        daysAhead: 30,
        sameDayCutoffHours: 6,
      );

      expect(period.acceptsStartAt(_jst('2026-11-20T00:30')), isTrue);
    });

    test('昨日以前は入らない', () {
      final period = BookingPeriod.at(
        _jst('2026-11-19T08:00'),
        daysAhead: 30,
        sameDayCutoffHours: 1,
      );

      expect(period.acceptsStartAt(_jst('2026-11-18T18:00')), isFalse);
    });
  });

  test('今日は、現在時刻の日本時間の日付で決まる（端末のタイムゾーンに依存しない）', () {
    // 日本時間 2026-11-20 0:00 は UTC では 11-19 15:00。
    BookingPeriod at(DateTime now) =>
        BookingPeriod.at(now, daysAhead: 30, sameDayCutoffHours: null);
    final now = DateTime.utc(2026, 11, 19, 15);
    expect(at(now).first, const JstDate(2026, 11, 21));
    expect(at(now.toLocal()).first, const JstDate(2026, 11, 21));
    expect(
      at(DateTime.utc(2026, 11, 19, 14, 59)).first,
      const JstDate(2026, 11, 20),
    );
  });

  group('同じ期間か（購読の鍵には、日付の範囲だけを使う）', () {
    test('求めた時刻が違えば、別の期間（締切の判定が変わるため）', () {
      BookingPeriod at(String iso) => BookingPeriod.at(
        _jst(iso),
        daysAhead: 30,
        sameDayCutoffHours: 3,
      );

      expect(at('2026-11-19T13:10'), isNot(at('2026-11-19T14:10')));
      expect(at('2026-11-19T13:10'), at('2026-11-19T13:10'));
    });

    test('同じ日に求めれば、範囲（最初の日と最後の日）は同じ', () {
      BookingPeriod at(String iso) => BookingPeriod.at(
        _jst(iso),
        daysAhead: 30,
        sameDayCutoffHours: 3,
      );

      expect(at('2026-11-19T13:10').range, at('2026-11-19T14:10').range);
      expect(at('2026-11-19T13:10').range, (
        first: const JstDate(2026, 11, 19),
        last: const JstDate(2026, 12, 19),
      ));
    });
  });
}
