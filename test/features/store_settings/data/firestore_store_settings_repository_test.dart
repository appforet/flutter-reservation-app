import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/data/firestore_store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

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
}
