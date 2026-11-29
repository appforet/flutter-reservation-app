import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

// 今日は 2026-11-19（木）。期間は 11-20（金）〜12-19（土）。当日予約は受け付けない
// （表には今日も出し、今日の空きはお電話で受ける）。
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

/// 毎日 [open]〜[close] に営業する営業時間。
BusinessHours _everyDay(JstTime open, JstTime close) => BusinessHours(
  byWeekday: {
    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++)
      weekday: DayHours(isOpen: true, openTime: open, closeTime: close),
  },
);

SlotAvailability _availability({
  int durationMinutes = 60,
  Set<JstDate> closedDates = const {},
  List<DateTime> occupied = const [],
  BusinessHours? hours,
  int slotIntervalMinutes = 30,
  JstTime now = const JstTime(9, 0),
}) => SlotAvailability(
  period: BookingPeriod.at(
    _today.at(now),
    daysAhead: 30,
    sameDayCutoffHours: null,
  ),
  hours: hours ?? _hours,
  slotIntervalMinutes: slotIntervalMinutes,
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

    test('31 日後は -、当日は ○ にしない。翌日と 30 日後ちょうどの日は受け付ける', () {
      final availability = _availability();
      const time = JstTime(10, 0);
      expect(availability.markAt(_today, time), isNot(SlotMark.available));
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

  group('予約枠の間隔（#112 要件 8・14）', () {
    test('60 分なら、営業時間の開始時刻から 1 時間おき。間の 30 分の時刻は -', () {
      final availability = _availability(slotIntervalMinutes: 60);
      expect(availability.slotTimesOf(_friday), [
        for (var hour = 10; hour <= 18; hour++) JstTime(hour, 0),
      ]);
      expect(
        availability.markAt(_friday, const JstTime(11, 0)),
        SlotMark.available,
      );
      expect(
        availability.markAt(_friday, const JstTime(10, 30)),
        SlotMark.notAccepting,
      );
    });

    test('30 分の時刻（10:30）に始まる日は、10:30・11:30…と並ぶ（Open Questions 2）', () {
      final availability = _availability(
        slotIntervalMinutes: 60,
        hours: _everyDay(const JstTime(10, 30), const JstTime(19, 0)),
        durationMinutes: 30,
      );
      expect(availability.slotTimesOf(_friday), [
        for (var hour = 10; hour <= 18; hour++) JstTime(hour, 30),
      ]);
      expect(
        availability.markAt(_friday, const JstTime(11, 0)),
        SlotMark.notAccepting,
      );
      expect(
        availability.markAt(_friday, const JstTime(18, 30)),
        SlotMark.available,
      );
    });

    test('終わりが間隔の区切りでない日（〜18:30）は、所要時間が収まらない最後の予約枠を × にする', () {
      final hours = _everyDay(const JstTime(10, 0), const JstTime(18, 30));
      // 最後の予約枠は 18:00。30 分のメニューは 18:30 に終わるので ○。
      expect(
        _availability(
          slotIntervalMinutes: 60,
          hours: hours,
          durationMinutes: 30,
        ).markAt(_friday, const JstTime(18, 0)),
        SlotMark.available,
      );
      // 60 分のメニューは 19:00 までかかるので ×。
      expect(
        _availability(
          slotIntervalMinutes: 60,
          hours: hours,
        ).markAt(_friday, const JstTime(18, 0)),
        SlotMark.unavailable,
      );
    });

    test('30 分の間隔のときに入った 10:30 の予約は、60 分にしても時間を押さえたまま', () {
      // 10:30〜11:30 の 60 分の予約（占有の記録は 10:30 と 11:00）。
      final availability = _availability(
        slotIntervalMinutes: 60,
        occupied: [_at(_friday, 10, 30), _at(_friday, 11)],
      );
      // 10:00〜11:00 と 11:00〜12:00 は、その予約と重なるので ×。
      expect(
        availability.markAt(_friday, const JstTime(10, 0)),
        SlotMark.unavailable,
      );
      expect(
        availability.markAt(_friday, const JstTime(11, 0)),
        SlotMark.unavailable,
      );
      // 予約の時刻そのもの（10:30）は、新しい間隔の予約枠ではないので -。
      expect(
        availability.markAt(_friday, const JstTime(10, 30)),
        SlotMark.notAccepting,
      );
      // 重ならない予約枠は ○。空き枠の一覧も壊れない。
      expect(
        availability.markAt(_friday, const JstTime(12, 0)),
        SlotMark.available,
      );
      expect(
        availability.allAvailableSlots().where(
          (slot) => JstDate.fromInstant(slot) == _friday,
        ),
        [for (var hour = 12; hour <= 18; hour++) _at(_friday, hour)],
      );
    });

    test('30 分のメニューなら、前の予約の直前（10:00〜10:30）は ○', () {
      final availability = _availability(
        slotIntervalMinutes: 60,
        durationMinutes: 30,
        occupied: [_at(_friday, 10, 30)],
      );
      expect(
        availability.markAt(_friday, const JstTime(10, 0)),
        SlotMark.available,
      );
      expect(
        availability.markAt(_friday, const JstTime(11, 0)),
        SlotMark.available,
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
          slotIntervalMinutes: 30,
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

    test('締切があれば、今予約できるいちばん早い予約枠（16:30）の締切（13:30）に印が変わる', () {
      expect(sameDay().nextTodayChangeAt(), _at(_today, 13, 30));
    });

    test('受け付けるときは、今日の予約枠に電話の印を出さない', () {
      final availability = sameDay();
      for (final time in availability.slotTimesOf(_today)) {
        expect(
          availability.markAt(_today, time),
          isNot(SlotMark.callToBook),
        );
      }
    });
  });

  group('当日予約を受け付けないときの今日（お電話で受ける）', () {
    // 今は 2026-11-19（木）13:10。

    test('今より後に始まる、空いている予約枠は電話の印', () {
      final availability = _availability(now: const JstTime(13, 10));
      expect(
        availability.markAt(_today, const JstTime(13, 30)),
        SlotMark.callToBook,
      );
      expect(
        availability.markAt(_today, const JstTime(18, 0)),
        SlotMark.callToBook,
      );
    });

    test('今より前・今ちょうどに始まる予約枠は「-」', () {
      final availability = _availability(now: const JstTime(13, 0));
      expect(
        availability.markAt(_today, const JstTime(10, 0)),
        SlotMark.notAccepting,
      );
      expect(
        availability.markAt(_today, const JstTime(13, 0)),
        SlotMark.notAccepting,
      );
      expect(
        availability.markAt(_today, const JstTime(13, 30)),
        SlotMark.callToBook,
      );
    });

    test('埋まっている予約枠と、閉店までに収まらない予約枠は ×', () {
      final availability = _availability(
        now: const JstTime(13, 10),
        occupied: [_at(_today, 15)],
      );
      expect(
        availability.markAt(_today, const JstTime(15, 0)),
        SlotMark.unavailable,
      );
      expect(
        availability.markAt(_today, const JstTime(14, 30)),
        SlotMark.unavailable,
      );
      expect(
        availability.markAt(_today, const JstTime(18, 30)),
        SlotMark.unavailable,
      );
    });

    test('休業日・定休日・営業時間外は「-」で、休業日・定休日はお休みの日', () {
      final closed = _availability(closedDates: {_today});
      expect(
        closed.markAt(_today, const JstTime(10, 0)),
        SlotMark.notAccepting,
      );
      expect(closed.isClosedOn(_today), isTrue);
      expect(closed.shownHoursOf(_today), isNull);

      // 今日（木曜）を定休日にする。
      final weekdayOff = _availability(
        hours: BusinessHours(
          byWeekday: {
            for (
              var weekday = DateTime.monday;
              weekday <= DateTime.sunday;
              weekday++
            )
              weekday: DayHours(
                isOpen: weekday != DateTime.thursday,
                openTime: const JstTime(10, 0),
                closeTime: const JstTime(19, 0),
              ),
          },
        ),
      );
      expect(
        weekdayOff.markAt(_today, const JstTime(10, 0)),
        SlotMark.notAccepting,
      );
      expect(weekdayOff.isClosedOn(_today), isTrue);

      expect(
        _availability().markAt(_today, const JstTime(19, 0)),
        SlotMark.notAccepting,
      );
    });

    test('表に出す営業時間には今日も入るが、予約できる営業時間には入らない', () {
      final availability = _availability();
      expect(availability.shownHoursOf(_today)?.openTime, const JstTime(10, 0));
      expect(availability.acceptingHoursOf(_today), isNull);
      expect(availability.slotTimesOf(_today), isEmpty);
    });

    test('電話の印は空き枠に数えない（空き枠の一覧・空きがあるか）', () {
      // 期間の日（翌日〜）を全部休業日にして、今日だけ空きがある。
      final availability = _availability(
        now: const JstTime(13, 10),
        closedDates: {
          for (var i = 1; i <= 30; i++) _today.addDays(i),
        },
      );
      expect(
        availability.markAt(_today, const JstTime(13, 30)),
        SlotMark.callToBook,
      );
      expect(availability.allAvailableSlots(), isEmpty);
      expect(availability.hasAnyAvailable, isFalse);
      expect(availability.hasAvailableIn([_today]), isFalse);
    });

    test('今より後に始まるいちばん早い予約枠の開始時刻に、印が変わる', () {
      expect(
        _availability(now: const JstTime(13, 10)).nextTodayChangeAt(),
        _at(_today, 13, 30),
      );
      // ちょうど開始時刻なら、その次の予約枠。
      expect(
        _availability(now: const JstTime(13, 30)).nextTodayChangeAt(),
        _at(_today, 14),
      );
      // 開店前（既定の 9:00）なら、開店の時刻。
      expect(
        _availability().nextTodayChangeAt(),
        _at(_today, 10),
      );
    });

    test('埋まっている予約枠の開始時刻でも、印が変わる時刻にする', () {
      // × から − に変わる時刻も、求め直しの時刻に入る。
      expect(
        _availability(
          now: const JstTime(13, 10),
          occupied: [_at(_today, 13, 30)],
        ).nextTodayChangeAt(),
        _at(_today, 13, 30),
      );
    });

    test('今日に、今より後に始まる予約枠がなければ null', () {
      expect(
        _availability(now: const JstTime(18, 40)).nextTodayChangeAt(),
        isNull,
      );
      expect(_availability(closedDates: {_today}).nextTodayChangeAt(), isNull);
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
        slotIntervalMinutes: 30,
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
        slotIntervalMinutes: 30,
        // 日本時間 2026-11-20 0:00 なので、今日は 11-20、最初の日は 11-21。
        now: DateTime.utc(2026, 11, 19, 15),
      );
      expect(JstDate.fromInstant(slots.first), const JstDate(2026, 11, 21));
    });
  });
}
