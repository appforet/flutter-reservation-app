import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/open_slots.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

import '../../../support/fixed_clock.dart';

// 今日は 2026-11-19（木）。
const _today = JstDate(2026, 11, 19);

/// 月曜は定休日、火〜日は 10:00〜12:00（数えやすいように短くする）。
final _hours = BusinessHours(
  byWeekday: {
    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++)
      weekday: DayHours(
        isOpen: weekday != DateTime.monday,
        openTime: const JstTime(10, 0),
        closeTime: const JstTime(12, 0),
      ),
  },
);

DateTime _at(JstDate date, int hour, [int minute = 0]) =>
    date.at(JstTime(hour, minute));

List<DateTime> _openSlots({
  required DateTime now,
  BusinessHours? hours,
  Set<JstDate> closedDates = const {},
  List<DateTime> occupied = const [],
  int? sameDayCutoffHours,
  int slotIntervalMinutes = 30,
}) => todayOpenSlotStarts(
  clock: FixedClock(now),
  hours: hours ?? _hours,
  closedDates: closedDates,
  occupiedSlotStarts: occupied,
  sameDayCutoffHours: sameDayCutoffHours,
  slotIntervalMinutes: slotIntervalMinutes,
);

void main() {
  test('開店前なら、営業時間内の予約枠の開始時刻を 30 分おきに早い順で返す', () {
    expect(_openSlots(now: _at(_today, 8)), [
      _at(_today, 10),
      _at(_today, 10, 30),
      _at(_today, 11),
      _at(_today, 11, 30),
    ]);
  });

  group('予約枠の間隔（#112 要件 18）', () {
    test('60 分なら、営業時間の開始時刻から 1 時間おきの予約枠を数える', () {
      expect(_openSlots(now: _at(_today, 8), slotIntervalMinutes: 60), [
        _at(_today, 10),
        _at(_today, 11),
      ]);
    });

    test('30 分の時刻（10:30）に始まる日は、10:30・11:30 を数える', () {
      final hours = BusinessHours(
        byWeekday: {
          for (var w = DateTime.monday; w <= DateTime.sunday; w++)
            w: const DayHours(
              isOpen: true,
              openTime: JstTime(10, 30),
              closeTime: JstTime(12, 30),
            ),
        },
      );
      expect(
        _openSlots(now: _at(_today, 8), hours: hours, slotIntervalMinutes: 60),
        [_at(_today, 10, 30), _at(_today, 11, 30)],
      );
    });

    test('前の間隔で入った 10:30 の予約があっても、10:00 の予約枠の始めの 30 分が空いていれば数える', () {
      // 占有の記録は 10:30 と 11:00（10:30〜11:30 の予約）。
      expect(
        _openSlots(
          now: _at(_today, 8),
          slotIntervalMinutes: 60,
          occupied: [_at(_today, 10, 30), _at(_today, 11)],
        ),
        [_at(_today, 10)],
        reason: '11:00 は占有の記録があるので数えない',
      );
    });
  });

  test('開始時刻が今より前の予約枠と、今ちょうどの予約枠は数えない', () {
    expect(_openSlots(now: _at(_today, 10, 30)), [
      _at(_today, 11),
      _at(_today, 11, 30),
    ]);
    expect(_openSlots(now: _at(_today, 10, 59)), [
      _at(_today, 11),
      _at(_today, 11, 30),
    ]);
  });

  group('当日予約を受け付けるとき（#112 要件 18）', () {
    test('締切を過ぎた予約枠（開始が「今＋締切の時間」と同じか前）は数えない', () {
      // 「開始1時間前」で今が 9:30 なら、10:30 はちょうどなので数えず、11:00 から。
      expect(_openSlots(now: _at(_today, 9, 30), sameDayCutoffHours: 1), [
        _at(_today, 11),
        _at(_today, 11, 30),
      ]);
    });

    test('締切の 1 分前なら、その予約枠を数える', () {
      expect(_openSlots(now: _at(_today, 9, 29), sameDayCutoffHours: 1), [
        _at(_today, 10, 30),
        _at(_today, 11),
        _at(_today, 11, 30),
      ]);
    });

    test('締切の 1 分後は、その予約枠を数えない', () {
      expect(_openSlots(now: _at(_today, 9, 31), sameDayCutoffHours: 1), [
        _at(_today, 11),
        _at(_today, 11, 30),
      ]);
    });

    test('受け付けないとき（null）は、今より後の予約枠を数える（今までどおり）', () {
      expect(_openSlots(now: _at(_today, 9, 30)), hasLength(4));
    });
  });

  test('最後の予約枠の開始時刻を過ぎたら 0', () {
    expect(_openSlots(now: _at(_today, 11, 30)), isEmpty);
  });

  test('占有の記録がある予約枠は数えない（ほかの日の記録は関係しない）', () {
    expect(
      _openSlots(
        now: _at(_today, 8),
        occupied: [
          _at(_today, 10, 30),
          _at(_today, 11),
          _at(_today.addDays(1), 10),
          _at(_today.addDays(-1), 11, 30),
        ],
      ),
      [_at(_today, 10), _at(_today, 11, 30)],
    );
  });

  test('今日が休業日なら 0（ほかの日の休業日は関係しない）', () {
    expect(
      _openSlots(now: _at(_today, 8), closedDates: {_today}),
      isEmpty,
    );
    expect(
      _openSlots(now: _at(_today, 8), closedDates: {_today.addDays(1)}),
      hasLength(4),
    );
  });

  test('今日が定休日の曜日なら 0', () {
    const monday = JstDate(2026, 11, 23);
    expect(_openSlots(now: _at(monday, 8)), isEmpty);
  });

  test('担当者がいないとき（すべての曜日が営業しない営業時間）は 0', () {
    expect(
      _openSlots(now: _at(_today, 8), hours: BusinessHours.allClosed),
      isEmpty,
    );
  });

  test('今日は日本時間の日付で決める（UTC では前の日の 15:00 からが今日）', () {
    // 日本時間 2026-11-23（月、定休日）0:00 は、UTC では 11-22 15:00。
    final mondayMidnight = _at(const JstDate(2026, 11, 23), 0);
    expect(
      _openSlots(now: mondayMidnight.subtract(const Duration(minutes: 1))),
      isEmpty,
      reason: '日本時間 11-22（日）23:59。営業時間を過ぎている',
    );
    expect(_openSlots(now: mondayMidnight), isEmpty, reason: '月曜は定休日');
    final sunday = _at(const JstDate(2026, 11, 22), 0);
    expect(
      _openSlots(now: sunday),
      hasLength(4),
      reason: '日本時間 11-22（日）0:00 は、UTC では 11-21（土）',
    );
  });

  group('選んだ日の空きの予約枠（openSlotStartsOn、スタッフの予約一覧）', () {
    List<DateTime> openSlotsOn(
      JstDate date, {
      required DateTime now,
      Set<JstDate> closedDates = const {},
      List<DateTime> occupied = const [],
    }) => openSlotStartsOn(
      date: date,
      now: now,
      hours: _hours,
      closedDates: closedDates,
      occupiedSlotStarts: occupied,
      sameDayCutoffHours: null,
      slotIntervalMinutes: 30,
    );

    test('今日は、開始時刻が今より後の予約枠だけを数える（todayOpenSlotStarts と同じ）', () {
      expect(openSlotsOn(_today, now: _at(_today, 10, 30)), [
        _at(_today, 11),
        _at(_today, 11, 30),
      ]);
    });

    test('今日より後の日は、営業時間内で占有の記録がない予約枠をすべて数える', () {
      final tomorrow = _today.addDays(1);
      expect(
        openSlotsOn(
          tomorrow,
          now: _at(_today, 23, 59),
          occupied: [_at(tomorrow, 10, 30), _at(_today, 11)],
        ),
        [_at(tomorrow, 10), _at(tomorrow, 11), _at(tomorrow, 11, 30)],
      );
    });

    test('今日より前の日は 0（予約できないため）', () {
      expect(openSlotsOn(_today.addDays(-1), now: _at(_today, 0)), isEmpty);
    });

    test('休業日・定休日の曜日は 0', () {
      final tomorrow = _today.addDays(1);
      expect(
        openSlotsOn(tomorrow, now: _at(_today, 8), closedDates: {tomorrow}),
        isEmpty,
      );
      expect(
        openSlotsOn(const JstDate(2026, 11, 23), now: _at(_today, 8)),
        isEmpty,
        reason: '月曜は定休日',
      );
    });
  });
}
