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
}
