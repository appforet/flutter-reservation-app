import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/home/domain/weekly_hours.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

DayHours _open(int openHour, int closeHour) => DayHours(
  isOpen: true,
  openTime: JstTime(openHour, 0),
  closeTime: JstTime(closeHour, 0),
);

BusinessHours _hours(Map<int, DayHours> byWeekday) =>
    BusinessHours(byWeekday: byWeekday);

void main() {
  group('お店の営業時間の行（同じ時刻の曜日をまとめる）', () {
    test('同じ時刻の曜日を 1 行にまとめ、行は月曜から数えて最初に出てくる曜日の順に並べる', () {
      final summary = WeeklyHours.of(
        _hours({
          DateTime.monday: _open(10, 20),
          DateTime.tuesday: _open(10, 20),
          DateTime.wednesday: _open(10, 20),
          DateTime.thursday: DayHours.defaultClosed,
          DateTime.friday: _open(10, 20),
          DateTime.saturday: _open(10, 20),
          DateTime.sunday: _open(10, 17),
        }),
      );

      expect(summary.groups.map((group) => group.weekdays), [
        [
          DateTime.monday,
          DateTime.tuesday,
          DateTime.wednesday,
          DateTime.friday,
          DateTime.saturday,
        ],
        [DateTime.sunday],
      ]);
      expect(
        summary.groups.map((group) => (group.openTime, group.closeTime)),
        [
          (const JstTime(10, 0), const JstTime(20, 0)),
          (const JstTime(10, 0), const JstTime(17, 0)),
        ],
      );
      expect(summary.closedWeekdays, [DateTime.thursday]);
    });

    test('営業しない曜日と、決まっていない曜日は、定休日に並べる', () {
      final summary = WeeklyHours.of(
        _hours({
          DateTime.tuesday: _open(10, 19),
          DateTime.wednesday: DayHours.defaultClosed,
        }),
      );

      expect(summary.groups.single.weekdays, [DateTime.tuesday]);
      expect(summary.closedWeekdays, [
        DateTime.monday,
        DateTime.wednesday,
        DateTime.thursday,
        DateTime.friday,
        DateTime.saturday,
        DateTime.sunday,
      ]);
    });

    test('開始か終了の時刻が違えば、別の行にする', () {
      final summary = WeeklyHours.of(
        _hours({
          for (
            var weekday = DateTime.monday;
            weekday <= DateTime.sunday;
            weekday++
          )
            weekday: switch (weekday) {
              DateTime.monday => _open(9, 19),
              DateTime.tuesday => _open(10, 18),
              _ => _open(10, 19),
            },
        }),
      );

      expect(summary.groups.map((group) => group.weekdays), [
        [DateTime.monday],
        [DateTime.tuesday],
        [
          DateTime.wednesday,
          DateTime.thursday,
          DateTime.friday,
          DateTime.saturday,
          DateTime.sunday,
        ],
      ]);
      expect(summary.closedWeekdays, isEmpty);
    });

    test('毎日休みなら、営業時間の行はない', () {
      final summary = WeeklyHours.of(_hours({}));

      expect(summary.groups, isEmpty);
      expect(summary.closedWeekdays, hasLength(7));
    });
  });
}
