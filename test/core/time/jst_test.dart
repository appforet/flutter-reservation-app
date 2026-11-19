import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';

void main() {
  group('JstDate', () {
    test('時刻から、日本時間の日付を求める（UTC の 15:00 は日本時間の翌日 0:00）', () {
      expect(
        JstDate.fromInstant(DateTime.utc(2026, 11, 19, 14, 59)),
        const JstDate(2026, 11, 19),
      );
      expect(
        JstDate.fromInstant(DateTime.utc(2026, 11, 19, 15)),
        const JstDate(2026, 11, 20),
      );
    });

    test('端末のタイムゾーンに依存しない（同じ時刻なら、ローカルの DateTime でも同じ日付）', () {
      final instant = DateTime.utc(2026, 11, 19, 15);
      expect(
        JstDate.fromInstant(instant.toLocal()),
        JstDate.fromInstant(instant),
      );
    });

    test('日数を足す（月・年をまたぐ）', () {
      expect(
        const JstDate(2026, 11, 30).addDays(1),
        const JstDate(2026, 12, 1),
      );
      expect(const JstDate(2026, 12, 31).addDays(1), const JstDate(2027, 1, 1));
      expect(
        const JstDate(2027, 1, 1).addDays(-1),
        const JstDate(2026, 12, 31),
      );
    });

    test('2 つの日付の間の日数', () {
      expect(
        const JstDate(2026, 11, 19).daysUntil(const JstDate(2026, 12, 19)),
        30,
      );
      expect(
        const JstDate(2026, 11, 20).daysUntil(const JstDate(2026, 11, 19)),
        -1,
      );
    });

    test('曜日（月曜が 1、日曜が 7）', () {
      expect(const JstDate(2026, 11, 16).weekday, DateTime.monday);
      expect(const JstDate(2026, 11, 22).weekday, DateTime.sunday);
    });

    test('yyyy-MM-dd の文字列との変換', () {
      expect(const JstDate(2026, 1, 5).toIsoString(), '2026-01-05');
      expect(JstDate.parse('2026-01-05'), const JstDate(2026, 1, 5));
      expect(() => JstDate.parse('2026/01/05'), throwsFormatException);
    });

    test('日本時間のその日のその時刻を、時刻（UTC）にする', () {
      final instant = const JstDate(2026, 11, 12).at(const JstTime(10, 0));
      expect(instant, DateTime.utc(2026, 11, 12, 1));
      expect(instant.isUtc, isTrue);
      // 技術的な決定 48 の例: 日本時間 2026-11-12 10:00 は 1794445200 秒。
      expect(instant.millisecondsSinceEpoch ~/ 1000, 1794445200);
    });

    test('at() は普通の UTC の DateTime を返し、どちら側から比べても等しい', () {
      final instant = const JstDate(2026, 11, 12).at(const JstTime(10, 0));
      final plain = DateTime.utc(2026, 11, 12, 1);
      expect(instant == plain, isTrue);
      expect(plain == instant, isTrue);
      expect({plain}.contains(instant), isTrue);
      expect({instant}.contains(plain), isTrue);
    });
  });

  group('JstTime', () {
    test('"10:00" の形の文字列との変換', () {
      expect(JstTime.parse('09:30'), const JstTime(9, 30));
      expect(JstTime.parse('19:00'), const JstTime(19, 0));
      expect(const JstTime(9, 30).toHhMm(), '09:30');
      expect(() => JstTime.parse('9:3'), throwsFormatException);
      expect(() => JstTime.parse('24:00'), throwsFormatException);
    });

    test('0:00 からの分で比べ、分を足せる', () {
      expect(const JstTime(10, 30).minutesSinceMidnight, 630);
      expect(JstTime.fromMinutes(630), const JstTime(10, 30));
      expect(const JstTime(10, 30).addMinutes(30), const JstTime(11, 0));
      expect(const JstTime(10, 0).compareTo(const JstTime(9, 30)), 1);
    });

    test('時刻から、日本時間の時刻を求める', () {
      expect(
        JstTime.fromInstant(DateTime.utc(2026, 11, 19, 15, 30)),
        const JstTime(0, 30),
      );
    });
  });
}
