import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/booking_week.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/reservation/domain/week_grid.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

DayHours _open(int openHour, int closeHour) => DayHours(
  isOpen: true,
  openTime: JstTime(openHour, 0),
  closeTime: JstTime(closeHour, 0),
);

const DayHours _closed = DayHours.defaultClosed;

/// 月曜は定休日、火〜日は 10:00〜19:00（初期データと同じ）。
final _standardHours = BusinessHours(
  byWeekday: {
    DateTime.monday: _closed,
    for (var w = DateTime.tuesday; w <= DateTime.sunday; w++) w: _open(10, 19),
  },
);

WeekGrid _grid({
  required JstDate today,
  BusinessHours? hours,
  Set<JstDate> closedDates = const {},
  List<DateTime> occupied = const [],
  int durationMinutes = 60,
  int weekIndex = 0,
  int slotIntervalMinutes = 30,
  int? sameDayCutoffHours,
}) {
  final period = BookingPeriod.at(
    today.at(const JstTime(9, 0)),
    daysAhead: 30,
    sameDayCutoffHours: sameDayCutoffHours,
  );
  var week = BookingWeek.first(period);
  for (var i = 0; i < weekIndex; i++) {
    week = week.next;
  }
  return WeekGrid.build(
    week: week,
    availability: SlotAvailability(
      period: period,
      hours: hours ?? _standardHours,
      closedDates: closedDates,
      occupiedSlotStarts: occupied,
      durationMinutes: durationMinutes,
      slotIntervalMinutes: slotIntervalMinutes,
    ),
  );
}

SlotMark _markOf(WeekGrid grid, JstDate date, JstTime time) {
  final column = grid.dates.indexOf(date);
  final row = grid.times.indexOf(time);
  return grid.marks[row][column];
}

void main() {
  // 今日は 2026-11-12（木）9:00。当日予約は受け付けないが、表は今日の 12 日（木）
  // 〜18 日（水）。予約できるのは 13 日（金）から。16 日（月）は定休日。
  const today = JstDate(2026, 11, 12);
  const friday = JstDate(2026, 11, 13);
  const monday = JstDate(2026, 11, 16);

  group('ます目の印', () {
    test('定休日・休業日・営業時間外・期間の外が「-」になる', () {
      final grid = _grid(
        today: today,
        closedDates: {const JstDate(2026, 11, 18)},
        // 金曜だけ 12:00 開店にして、10:00 の行を営業時間外にする。
        hours: _standardHours.copyWith(
          byWeekday: {
            ..._standardHours.byWeekday,
            DateTime.friday: _open(12, 19),
          },
        ),
      );
      const ten = JstTime(10, 0);
      expect(_markOf(grid, monday, ten), SlotMark.notAccepting);
      expect(
        _markOf(grid, const JstDate(2026, 11, 18), ten),
        SlotMark.notAccepting,
      );
      expect(_markOf(grid, friday, ten), SlotMark.notAccepting);
      expect(_markOf(grid, friday, const JstTime(12, 0)), SlotMark.available);
    });

    test('予約済みの占有と重なる時刻・所要時間ぶん空いていない時刻・営業時間の終わりに収まらない時刻が「×」になる', () {
      // 金曜の 11:00 が埋まっている。60 分のメニュー。
      final grid = _grid(
        today: today,
        occupied: [friday.at(const JstTime(11, 0))],
      );
      expect(_markOf(grid, friday, const JstTime(11, 0)), SlotMark.unavailable);
      expect(
        _markOf(grid, friday, const JstTime(10, 30)),
        SlotMark.unavailable,
      );
      // 予約が入っていなくても、18:30 からの 60 分は 19:00 に収まらない。
      expect(
        _markOf(grid, friday, const JstTime(18, 30)),
        SlotMark.unavailable,
      );
      expect(_markOf(grid, friday, const JstTime(18, 0)), SlotMark.available);
    });

    test('30 日後を含む週で、31 日目以降の列が「-」になる', () {
      // 5 週目は 12-10（木）〜12-16（水）。30 日後は 12-12（土）。
      final grid = _grid(today: today, weekIndex: 4);
      expect(grid.dates.first, const JstDate(2026, 12, 10));
      const ten = JstTime(10, 0);
      expect(
        _markOf(grid, const JstDate(2026, 12, 12), ten),
        SlotMark.available,
      );
      for (var day = 13; day <= 16; day++) {
        final date = JstDate(2026, 12, day);
        for (final time in grid.times) {
          expect(_markOf(grid, date, time), SlotMark.notAccepting);
        }
      }
    });
  });

  group('当日予約を受け付けないときの今日の列', () {
    test('今日の列だけがお電話の日で、空いている予約枠は電話の印', () {
      final grid = _grid(
        today: today,
        occupied: [today.at(const JstTime(11, 0))],
      );
      expect(grid.dates.first, today);
      expect(grid.callOnlyDays, [
        true,
        false,
        false,
        false,
        false,
        false,
        false,
      ]);
      expect(_markOf(grid, today, const JstTime(10, 0)), SlotMark.callToBook);
      expect(_markOf(grid, today, const JstTime(11, 0)), SlotMark.unavailable);
      expect(_markOf(grid, friday, const JstTime(10, 0)), SlotMark.available);
    });

    test('電話の印は ○ に数えない', () {
      // 予約できる日（13〜18 日）をすべて休業日にして、今日だけ空きがある。
      final grid = _grid(
        today: today,
        closedDates: {for (var d = 13; d <= 18; d++) JstDate(2026, 11, d)},
      );
      expect(_markOf(grid, today, const JstTime(10, 0)), SlotMark.callToBook);
      expect(grid.hasAvailable, isFalse);
    });

    test('その週に営業するのが今日だけでも、今日の営業時間の行を出す', () {
      // 木曜だけ 11:00〜15:00 に営業する。1 週目の木曜は今日（12 日）だけ。
      final grid = _grid(
        today: today,
        hours: BusinessHours(
          byWeekday: {
            for (var w = DateTime.monday; w <= DateTime.sunday; w++)
              w: w == DateTime.thursday ? _open(11, 15) : _closed,
          },
        ),
      );
      expect(grid.times.first, const JstTime(11, 0));
      expect(grid.times.last, const JstTime(14, 30));
      expect(_markOf(grid, today, const JstTime(11, 0)), SlotMark.callToBook);
    });

    test('当日予約を受け付けるときは、お電話の日はなく、今日の列も ○ になる', () {
      final grid = _grid(today: today, sameDayCutoffHours: 2);
      expect(grid.dates.first, today);
      expect(grid.callOnlyDays, everyElement(isFalse));
      // 9:00 の 2 時間後より後の 11:30 は ○、11:00 は締切を過ぎて -。
      expect(_markOf(grid, today, const JstTime(11, 30)), SlotMark.available);
      expect(_markOf(grid, today, const JstTime(11, 0)), SlotMark.notAccepting);
    });
  });

  group('行の範囲', () {
    test('いちばん早い開始時刻から、いちばん遅い終了時刻の 30 分前まで', () {
      final grid = _grid(
        today: today,
        hours: _standardHours.copyWith(
          byWeekday: {
            ..._standardHours.byWeekday,
            DateTime.saturday: _open(9, 17),
            DateTime.sunday: _open(11, 20),
          },
        ),
      );
      expect(grid.times.first, const JstTime(9, 0));
      expect(grid.times.last, const JstTime(19, 30));
      expect(grid.times, hasLength(22));
    });

    test('開店時刻が 30 分の区切りに乗っていない曜日も、その日の枠の行を出して ○ にする', () {
      // 火曜（11-17）だけ 10:15 開店。ほかの曜日は 10:00 開店。
      final grid = _grid(
        today: today,
        hours: _standardHours.copyWith(
          byWeekday: {
            ..._standardHours.byWeekday,
            DateTime.tuesday: const DayHours(
              isOpen: true,
              openTime: JstTime(10, 15),
              closeTime: JstTime(19, 0),
            ),
          },
        ),
      );
      const tuesday = JstDate(2026, 11, 17);
      expect(grid.times, contains(const JstTime(10, 15)));
      expect(grid.times, contains(const JstTime(10, 0)));
      expect(grid.times, orderedEquals([...grid.times]..sort()));
      expect(_markOf(grid, tuesday, const JstTime(10, 15)), SlotMark.available);
      expect(_markOf(grid, tuesday, const JstTime(17, 45)), SlotMark.available);
      // 火曜の 10:00 は開店前、ほかの曜日の 10:15 は枠の区切りではない。
      expect(
        _markOf(grid, tuesday, const JstTime(10, 0)),
        SlotMark.notAccepting,
      );
      expect(
        _markOf(grid, friday, const JstTime(10, 15)),
        SlotMark.notAccepting,
      );
      expect(grid.hasAvailable, isTrue);
    });

    test('予約枠の間隔が 60 分なら、行は 1 時間おき（#112 要件 15）', () {
      final grid = _grid(today: today, slotIntervalMinutes: 60);
      expect(grid.times, [
        for (var hour = 10; hour <= 18; hour++) JstTime(hour, 0),
      ]);
      expect(_markOf(grid, friday, const JstTime(18, 0)), SlotMark.available);
    });

    test('60 分の間隔で 10:30 開店の曜日があれば、その日の 10:30・11:30…の行も出す', () {
      // 火曜（11-17）だけ 10:30 開店。ほかの曜日は 10:00 開店。
      final grid = _grid(
        today: today,
        slotIntervalMinutes: 60,
        hours: _standardHours.copyWith(
          byWeekday: {
            ..._standardHours.byWeekday,
            DateTime.tuesday: const DayHours(
              isOpen: true,
              openTime: JstTime(10, 30),
              closeTime: JstTime(19, 0),
            ),
          },
        ),
      );
      const tuesday = JstDate(2026, 11, 17);
      expect(grid.times, [
        for (var minutes = 10 * 60; minutes <= 18 * 60 + 30; minutes += 30)
          JstTime.fromMinutes(minutes),
      ]);
      expect(_markOf(grid, tuesday, const JstTime(10, 30)), SlotMark.available);
      expect(
        _markOf(grid, tuesday, const JstTime(11, 0)),
        SlotMark.notAccepting,
      );
      expect(
        _markOf(grid, friday, const JstTime(10, 30)),
        SlotMark.notAccepting,
      );
      expect(_markOf(grid, friday, const JstTime(11, 0)), SlotMark.available);
    });

    test('期間の外の日は、営業する曜日でも行の範囲の計算に入れない', () {
      // 5 週目の 12-13（日）以降は期間の外。日曜だけ 8:00〜21:00 にしても、行は広がらない。
      final grid = _grid(
        today: today,
        weekIndex: 4,
        hours: _standardHours.copyWith(
          byWeekday: {
            ..._standardHours.byWeekday,
            DateTime.sunday: _open(8, 21),
          },
        ),
      );
      expect(grid.times.first, const JstTime(10, 0));
      expect(grid.times.last, const JstTime(18, 30));
    });

    test('営業する日のない週は、行を出さない', () {
      final grid = _grid(
        today: today,
        hours: const BusinessHours(
          byWeekday: {
            DateTime.monday: _closed,
            DateTime.tuesday: _closed,
            DateTime.wednesday: _closed,
            DateTime.thursday: _closed,
            DateTime.friday: _closed,
            DateTime.saturday: _closed,
            DateTime.sunday: _closed,
          },
        ),
      );
      expect(grid.times, isEmpty);
      expect(grid.marks, isEmpty);
      expect(grid.hasAvailable, isFalse);
    });
  });

  group('○ があるか', () {
    test('その 7 日に ○ がなければ false', () {
      final grid = _grid(
        today: today,
        // 30 分ごとにすべて埋める。
        occupied: [
          for (var d = 13; d <= 18; d++)
            for (var m = 10 * 60; m < 19 * 60; m += 30)
              JstDate(2026, 11, d).at(JstTime.fromMinutes(m)),
        ],
      );
      expect(grid.times, isNotEmpty);
      expect(grid.hasAvailable, isFalse);
      expect(_grid(today: today).hasAvailable, isTrue);
    });
  });

  group('お休みの日（「休」）', () {
    test('定休日と休業日の列はお休み、営業する日と期間の外の営業日はお休みではない', () {
      final grid = _grid(
        today: today,
        closedDates: {const JstDate(2026, 11, 18)},
      );
      expect(grid.dates, [
        for (var d = 12; d <= 18; d++) JstDate(2026, 11, d),
      ]);
      // 12 木（今日）・13 金・14 土・15 日・16 月（定休日）・17 火・18 水（休業日）
      expect(grid.closedDays, [false, false, false, false, true, false, true]);
    });

    test('期間の外の日（今日など）も、定休日ならお休み、営業する曜日ならお休みではない', () {
      // 今日は 2026-11-16（月、定休日）。12 日（木）も期間の外。
      final period = BookingPeriod.at(
        const JstDate(2026, 11, 16).at(const JstTime(9, 0)),
        daysAhead: 30,
        sameDayCutoffHours: null,
      );
      final availability = SlotAvailability(
        period: period,
        hours: _standardHours,
        closedDates: const {},
        occupiedSlotStarts: const [],
        durationMinutes: 60,
        slotIntervalMinutes: 30,
      );
      expect(availability.isClosedOn(const JstDate(2026, 11, 16)), isTrue);
      expect(availability.isClosedOn(const JstDate(2026, 11, 12)), isFalse);
    });
  });
}
