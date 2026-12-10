import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/schedule_changes.dart';

void main() {
  test('曜日ごとの営業時間を写す', () {
    final hours = businessHoursFromFirestore({
      'monday': {'isOpen': false, 'openTime': '10:00', 'closeTime': '19:00'},
      'tuesday': {'isOpen': true, 'openTime': '09:30', 'closeTime': '18:00'},
    });
    // 2026-11-16 は月曜、11-17 は火曜。
    expect(hours.of(const JstDate(2026, 11, 16)), isNull);
    expect(
      hours.of(const JstDate(2026, 11, 17)),
      const DayHours(
        isOpen: true,
        openTime: JstTime(9, 30),
        closeTime: JstTime(18, 0),
      ),
    );
    // 書かれていない曜日は定休日。
    expect(hours.of(const JstDate(2026, 11, 18)), isNull);
  });

  test('営業時間のドキュメントがなければ、すべての曜日を定休日にする', () {
    expect(businessHoursFromFirestore(null), BusinessHours.allClosed);
  });

  group('読み込み元（#97、#87 要件 25 の「通信できない」）', () {
    test('サーバーで確かめた「ドキュメントなし」は、すべての曜日を定休日にする', () {
      expect(
        businessHoursFromSnapshot(isFromCache: false, data: null),
        BusinessHours.allClosed,
      );
    });

    test('端末のキャッシュから流れた「ドキュメントなし」（オフライン）は、読めなかったことにする', () {
      expect(
        () => businessHoursFromSnapshot(isFromCache: true, data: null),
        throwsA(isA<BusinessHoursUnavailableException>()),
      );
    });

    test(
      'キャッシュの「ドキュメントなし」のあとに、サーバーも「ドキュメントなし」と答えたら、同じ購読のまま全曜日を定休日にする',
      () async {
        final snapshots = StreamController<BusinessHoursSnapshot>();
        final events = <Object>[];
        final subscription = businessHoursFromSnapshots(snapshots.stream)
            .listen(
              events.add,
              onError: events.add,
            );
        addTearDown(subscription.cancel);

        snapshots
          ..add((isFromCache: true, data: null))
          ..add((isFromCache: false, data: null));
        await pumpEventQueue();

        expect(events, [
          isA<BusinessHoursUnavailableException>(),
          BusinessHours.allClosed,
        ]);
        await snapshots.close();
      },
    );

    test('キャッシュにある営業時間は、キャッシュからでもそのまま読む', () {
      final hours = businessHoursFromSnapshot(
        isFromCache: true,
        data: {
          'tuesday': {
            'isOpen': true,
            'openTime': '09:30',
            'closeTime': '18:00',
          },
        },
      );
      // 2026-11-17 は火曜。
      expect(hours.of(const JstDate(2026, 11, 17)), isNotNull);
    });
  });

  group('形のおかしいデータ', () {
    test('時刻のない曜日・読めない時刻の曜日は定休日として扱い、ほかの曜日は読む', () {
      final invalid = <String>[];
      final hours = businessHoursFromFirestore({
        // 定休日を時刻なしで保存した。
        'monday': {'isOpen': false},
        // 終了時刻が 24:00（JstTime では表せない）。
        'tuesday': {'isOpen': true, 'openTime': '10:00', 'closeTime': '24:00'},
        'wednesday': {
          'isOpen': true,
          'openTime': '10:00',
          'closeTime': '19:00',
        },
        'thursday': 'closed',
      }, onInvalid: invalid.add);

      expect(hours.of(const JstDate(2026, 11, 16)), isNull);
      expect(hours.of(const JstDate(2026, 11, 17)), isNull);
      expect(hours.of(const JstDate(2026, 11, 18)), isNotNull);
      expect(hours.of(const JstDate(2026, 11, 19)), isNull);
      // 定休日を時刻なしで書いたもの（monday）は、おかしなデータとしては記録しない。
      expect(invalid, hasLength(2));
    });

    test('休業日の date が読めないときはドキュメントの ID を使い、どちらも読めなければ外す', () {
      final invalid = <String>[];
      final dates = closedDatesFromFirestore([
        (id: '2026-11-25', data: {'date': '2026-11-25', 'isClosed': true}),
        (id: '2026-11-26', data: {'date': 'not a date', 'isClosed': true}),
        (id: 'broken', data: {'date': 20261127, 'isClosed': true}),
        (id: '2026-11-28', data: {'date': '2026-11-28', 'isClosed': false}),
      ], onInvalid: invalid.add);

      expect(dates, {const JstDate(2026, 11, 25), const JstDate(2026, 11, 26)});
      expect(invalid, hasLength(2));
    });
  });

  group('書き込むデータの形', () {
    test('営業時間は、月〜日のすべてを isOpen・openTime・closeTime で書く', () {
      final hours = BusinessHours.editable(
        const BusinessHours(
          byWeekday: {
            DateTime.tuesday: DayHours(
              isOpen: true,
              openTime: JstTime(9, 30),
              closeTime: JstTime(18, 0),
            ),
          },
        ),
      );

      final data = businessHoursToFirestore(hours);

      expect(data.keys, [
        'monday',
        'tuesday',
        'wednesday',
        'thursday',
        'friday',
        'saturday',
        'sunday',
      ]);
      expect(data['tuesday'], {
        'isOpen': true,
        'openTime': '09:30',
        'closeTime': '18:00',
      });
      expect(data['monday'], {
        'isOpen': false,
        'openTime': '10:00',
        'closeTime': '19:00',
      });
    });

    test('書いた営業時間を読むと、同じ営業時間になる', () {
      final hours = BusinessHours.editable(BusinessHours.allClosed).withDay(
        DateTime.friday,
        const DayHours(
          isOpen: true,
          openTime: JstTime(11, 0),
          closeTime: JstTime(20, 30),
        ),
      );

      final read = businessHoursFromFirestore(businessHoursToFirestore(hours));

      expect(read.of(const JstDate(2026, 11, 13)), hours.byWeekday[5]);
      expect(read.of(const JstDate(2026, 11, 16)), isNull);
    });

    test('休業日は、ID と同じ日付の date と isClosed: true を書く', () {
      expect(closedDateDocumentId(const JstDate(2026, 11, 25)), '2026-11-25');
      expect(closedDateToFirestore(const JstDate(2026, 11, 25)), {
        'date': '2026-11-25',
        'isClosed': true,
      });
    });
  });

  group('保存の書く値（scheduleWriteFromFirestore、#281 要件 12）', () {
    const today = JstDate(2026, 11, 12);

    test('ドキュメントがないときは、既定の値に変えた項目を当てる', () {
      final write = scheduleWriteFromFirestore(
        const ScheduleChanges()
            .withDay(
              DateTime.friday,
              const DayHours(
                isOpen: true,
                openTime: JstTime(10, 0),
                closeTime: JstTime(18, 0),
              ),
            )
            .withRule(
              BookingRuleField.slotIntervalMinutes,
              BookingRules.defaults.copyWith(slotIntervalMinutes: 60),
            ),
        businessHoursData: null,
        bookingRulesData: null,
        today: today,
      );

      expect(
        write.businessHours,
        BusinessHours.editable(BusinessHours.allClosed).withDay(
          DateTime.friday,
          const DayHours(
            isOpen: true,
            openTime: JstTime(10, 0),
            closeTime: JstTime(18, 0),
          ),
        ),
      );
      expect(
        write.bookingRules,
        BookingRules.defaults.copyWith(slotIntervalMinutes: 60),
      );
    });

    test('選択肢の外の値・形の正しくない曜日は、既定の値に直してから差し替える', () {
      final write = scheduleWriteFromFirestore(
        const ScheduleChanges()
            .withDay(DateTime.friday, DayHours.defaultClosed)
            .withRule(
              BookingRuleField.slotIntervalMinutes,
              BookingRules.defaults.copyWith(slotIntervalMinutes: 60),
            ),
        businessHoursData: {
          'monday': {'isOpen': true, 'openTime': '25:00'},
          'tuesday': {
            'isOpen': true,
            'openTime': '09:00',
            'closeTime': '18:00',
          },
        },
        bookingRulesData: {'bookingDaysAhead': 45, 'sameDayCutoffHours': 2},
        today: today,
      );

      expect(
        write.businessHours?.byWeekday[DateTime.monday],
        DayHours.defaultClosed,
      );
      expect(
        write.businessHours?.byWeekday[DateTime.tuesday],
        const DayHours(
          isOpen: true,
          openTime: JstTime(9, 0),
          closeTime: JstTime(18, 0),
        ),
      );
      expect(
        write.bookingRules,
        BookingRules.defaults.copyWith(
          slotIntervalMinutes: 60,
          sameDayCutoffHours: 2,
        ),
      );
    });
  });
}
