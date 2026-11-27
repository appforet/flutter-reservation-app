import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

// 今日は 2026-11-19（木）。期間は 11-20（金）〜12-19（土）。
const _today = JstDate(2026, 11, 19);
const _friday = JstDate(2026, 11, 20);
const _monday = JstDate(2026, 11, 23);

/// 月曜は定休日、火〜日は 10:00〜19:00（初期データと同じ）。
final _hours = BusinessHours(
  byWeekday: {
    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++)
      weekday: DayHours(
        isOpen: weekday != DateTime.monday,
        openTime: const JstTime(10, 0),
        closeTime: const JstTime(19, 0),
      ),
  },
);

SlotAvailability _availability({
  int durationMinutes = 60,
  Set<JstDate> closedDates = const {},
  List<DateTime> occupied = const [],
}) => SlotAvailability(
  period: BookingPeriod.at(
    _today.at(const JstTime(9, 0)),
    daysAhead: 30,
    sameDayCutoffHours: null,
  ),
  hours: _hours,
  closedDates: closedDates,
  occupiedSlotStarts: occupied,
  durationMinutes: durationMinutes,
);

DateTime _at(JstDate date, int hour, [int minute = 0]) =>
    date.at(JstTime(hour, minute));

void main() {
  group('ます目の印', () {
    test('営業時間内で空いていれば ○', () {
      expect(
        _availability().markAt(_friday, const JstTime(10, 0)),
        SlotMark.available,
      );
    });

    test('閉店ぎりぎり: 所要時間ぶんがちょうど収まる枠は ○、はみ出る枠は ×（予約がなくても）', () {
      final availability = _availability();
      expect(
        availability.markAt(_friday, const JstTime(18, 0)),
        SlotMark.available,
      );
      expect(
        availability.markAt(_friday, const JstTime(18, 30)),
        SlotMark.unavailable,
      );
    });

    test('既存の占有の記録と一部だけ重なる枠は ×、接するだけの枠は ○', () {
      // 11:00〜11:30 が埋まっている。60 分のメニュー。
      final availability = _availability(occupied: [_at(_friday, 11)]);
      // 10:30〜11:30 は後ろ半分が重なる。
      expect(
        availability.markAt(_friday, const JstTime(10, 30)),
        SlotMark.unavailable,
      );
      // 11:00〜12:00 は前半分が重なる。
      expect(
        availability.markAt(_friday, const JstTime(11, 0)),
        SlotMark.unavailable,
      );
      // 10:00〜11:00 と 11:30〜12:30 は接するだけ。
      expect(
        availability.markAt(_friday, const JstTime(10, 0)),
        SlotMark.available,
      );
      expect(
        availability.markAt(_friday, const JstTime(11, 30)),
        SlotMark.available,
      );
    });

    test('所要時間ぶん空いていない時刻は ×（30 分なら空いている）', () {
      // 12:00 だけが埋まっている。11:30 から 60 分は入らないが、30 分なら入る。
      final occupied = [_at(_friday, 12)];
      expect(
        _availability(
          occupied: occupied,
        ).markAt(_friday, const JstTime(11, 30)),
        SlotMark.unavailable,
      );
      expect(
        _availability(
          occupied: occupied,
          durationMinutes: 30,
        ).markAt(_friday, const JstTime(11, 30)),
        SlotMark.available,
      );
    });

    test('定休日・休業日・営業時間外は -', () {
      final availability = _availability(
        closedDates: {const JstDate(2026, 11, 25)},
      );
      expect(
        availability.markAt(_monday, const JstTime(10, 0)),
        SlotMark.notAccepting,
      );
      expect(
        availability.markAt(const JstDate(2026, 11, 25), const JstTime(10, 0)),
        SlotMark.notAccepting,
      );
      expect(
        availability.markAt(_friday, const JstTime(9, 30)),
        SlotMark.notAccepting,
      );
      expect(
        availability.markAt(_friday, const JstTime(19, 0)),
        SlotMark.notAccepting,
      );
    });

    test('期間の外（当日・31 日後）は -。翌日と 30 日後ちょうどの日は受け付ける', () {
      final availability = _availability();
      const time = JstTime(10, 0);
      expect(availability.markAt(_today, time), SlotMark.notAccepting);
      expect(availability.markAt(_friday, time), SlotMark.available);
      expect(
        availability.markAt(const JstDate(2026, 12, 19), time),
        SlotMark.available,
      );
      expect(
        availability.markAt(const JstDate(2026, 12, 20), time),
        SlotMark.notAccepting,
      );
    });

    test('予約枠は営業時間の開始時刻から 30 分おき。間の時刻は -', () {
      expect(
        _availability().markAt(_friday, const JstTime(10, 15)),
        SlotMark.notAccepting,
      );
    });
  });

  group('当日予約の締切（#112 要件 10・15）', () {
    // 今は 2026-11-19（木）13:10。「開始3時間前」なら、16:30 から予約できる。
    SlotAvailability sameDay({List<DateTime> occupied = const []}) =>
        SlotAvailability(
          period: BookingPeriod.at(
            _at(_today, 13, 10),
            daysAhead: 30,
            sameDayCutoffHours: 3,
          ),
          hours: _hours,
          closedDates: const {},
          occupiedSlotStarts: occupied,
          durationMinutes: 60,
        );

    test('締切を過ぎた今日の予約枠は「-」、締切の後の予約枠は ○', () {
      final availability = sameDay();

      expect(
        availability.markAt(_today, const JstTime(16, 0)),
        SlotMark.notAccepting,
      );
      expect(
        availability.markAt(_today, const JstTime(10, 0)),
        SlotMark.notAccepting,
      );
      expect(
        availability.markAt(_today, const JstTime(16, 30)),
        SlotMark.available,
      );
    });

    test('締切の後でも、埋まっている今日の予約枠は ×', () {
      expect(
        sameDay(
          occupied: [_at(_today, 17)],
        ).markAt(_today, const JstTime(17, 0)),
        SlotMark.unavailable,
      );
    });

    test('空き枠の一覧は、今日の締切の後の予約枠から始まる', () {
      expect(sameDay().allAvailableSlots().first, _at(_today, 16, 30));
    });

    test('受け付けないときは、今日の予約枠はすべて「-」', () {
      expect(
        _availability().markAt(_today, const JstTime(18, 0)),
        SlotMark.notAccepting,
      );
    });
  });

  group('空き枠の一覧', () {
    test('期間の全部の空き枠を、早い順に返す', () {
      final slots = availableSlots(
        hours: _hours,
        closedDates: const {},
        occupiedSlotStarts: [_at(_friday, 10)],
        durationMinutes: 60,
        daysAhead: 30,
        sameDayCutoffHours: null,
        // 日本時間 2026-11-19 20:00
        now: DateTime.utc(2026, 11, 19, 11),
      );
      // 金曜は 10:00 が埋まっているので、最初の空き枠は 10:30。
      expect(slots.first, _at(_friday, 10, 30));
      // 最後は 30 日後（12-19）の 18:00。
      expect(slots.last, _at(const JstDate(2026, 12, 19), 18));
      expect(slots, isNot(contains(_at(_friday, 10))));
      expect(slots, isNot(contains(_at(_today, 10))));
      expect(slots, orderedEquals([...slots]..sort()));
    });

    test('今日は現在時刻の日本時間の日付で決まる（UTC では前日の 15:00）', () {
      final slots = availableSlots(
        hours: _hours,
        closedDates: const {},
        occupiedSlotStarts: const [],
        durationMinutes: 60,
        daysAhead: 30,
        sameDayCutoffHours: null,
        // 日本時間 2026-11-20 0:00 なので、今日は 11-20、最初の日は 11-21。
        now: DateTime.utc(2026, 11, 19, 15),
      );
      expect(JstDate.fromInstant(slots.first), const JstDate(2026, 11, 21));
    });
  });
}
