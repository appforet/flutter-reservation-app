// 変えた項目と、書く値を作る差し替えの関数の単体テスト（#281 テストの方針 2）。
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/schedule_changes.dart';

const _today = JstDate(2026, 11, 12);

DayHours _open(int openHour, int closeHour) => DayHours(
  isOpen: true,
  openTime: JstTime(openHour, 0),
  closeTime: JstTime(closeHour, 0),
);

/// 月曜は定休日、火〜日は 10:00〜19:00。
final _latestHours = BusinessHours(
  byWeekday: {
    for (var weekday = DateTime.tuesday; weekday <= DateTime.sunday; weekday++)
      weekday: _open(10, 19),
  },
);

void main() {
  group('planScheduleWrite', () {
    test('変えた曜日だけを、最新の営業時間に差し替える', () {
      final write = planScheduleWrite(
        const ScheduleChanges().withDay(
          DateTime.friday,
          DayHours.defaultClosed,
        ),
        latestBusinessHours: _latestHours.withDay(
          DateTime.saturday,
          _open(9, 18),
        ),
        latestBookingRules: BookingRules.defaults,
        today: _today,
      );

      expect(
        write.businessHours,
        BusinessHours.editable(_latestHours)
            .withDay(DateTime.saturday, _open(9, 18))
            .withDay(DateTime.friday, DayHours.defaultClosed),
      );
    });

    test('変えた項目がない設定のドキュメントには書かない', () {
      final write = planScheduleWrite(
        const ScheduleChanges(),
        latestBusinessHours: _latestHours,
        latestBookingRules: BookingRules.defaults,
        today: _today,
      );

      expect(write.businessHours, isNull);
      expect(write.bookingRules, isNull);
      expect(write.addClosedDates, isEmpty);
      expect(write.removeClosedDates, isEmpty);
    });

    test('予約の決まりは、変えた項目だけを最新の値に差し替える（「受け付けない」の null も）', () {
      final latest = BookingRules.defaults.copyWith(
        bookingDaysAhead: 60,
        sameDayCutoffHours: 2,
      );
      final write = planScheduleWrite(
        const ScheduleChanges()
            .withRule(
              BookingRuleField.sameDayCutoffHours,
              BookingRules.defaults.copyWith(sameDayCutoffHours: null),
            )
            .withRule(
              BookingRuleField.slotIntervalMinutes,
              BookingRules.defaults.copyWith(slotIntervalMinutes: 60),
            ),
        latestBusinessHours: _latestHours,
        latestBookingRules: latest,
        today: _today,
      );

      expect(write.businessHours, isNull);
      expect(
        write.bookingRules,
        latest.copyWith(slotIntervalMinutes: 60, sameDayCutoffHours: null),
      );
    });

    test('書く営業時間が保存できない形なら、書かずに失敗にする（変えていない曜日に残っていても）', () {
      // コンソールで直接書いた、30 分単位でない土曜。
      final latest = _latestHours.withDay(
        DateTime.saturday,
        const DayHours(
          isOpen: true,
          openTime: JstTime(10, 15),
          closeTime: JstTime(19, 0),
        ),
      );

      expect(
        () => planScheduleWrite(
          const ScheduleChanges().withDay(
            DateTime.friday,
            DayHours.defaultClosed,
          ),
          latestBusinessHours: latest,
          latestBookingRules: BookingRules.defaults,
          today: _today,
        ),
        throwsA(isA<UnsavableBusinessHoursException>()),
      );
      // 営業時間を変えていなければ、ほかの設定は書ける。
      expect(
        planScheduleWrite(
          const ScheduleChanges().withRule(
            BookingRuleField.bookingDaysAhead,
            BookingRules.defaults.copyWith(bookingDaysAhead: 90),
          ),
          latestBusinessHours: latest,
          latestBookingRules: BookingRules.defaults,
          today: _today,
        ).bookingRules?.bookingDaysAhead,
        90,
      );
    });

    test('足す日・外す日を書く。今日より前の日は書かない', () {
      final write = planScheduleWrite(
        // JstDate は == を持つので、const の集まりにできない。
        ScheduleChanges(
          addedClosedDates: {
            const JstDate(2026, 11, 11),
            _today,
            const JstDate(2026, 11, 20),
          },
          removedClosedDates: {
            const JstDate(2026, 11, 10),
            const JstDate(2026, 11, 25),
          },
        ),
        latestBusinessHours: _latestHours,
        latestBookingRules: BookingRules.defaults,
        today: _today,
      );

      expect(write.addClosedDates, {_today, const JstDate(2026, 11, 20)});
      expect(write.removeClosedDates, {const JstDate(2026, 11, 25)});
    });
  });
}
