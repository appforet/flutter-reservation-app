import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_week.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 予約の画面で使う、日付・時刻・年月の表示の形。文言は ARB から作る。
extension ReservationFormat on AppLocalizations {
  /// 曜日の 1 文字（「金」）。
  String weekdayOf(JstDate date) =>
      weekdayShort(_weekdayKeys[date.weekday - 1]);

  /// 「11月20日（金）」の形。
  String monthDayWeekdayOf(JstDate date) =>
      monthDayWeekday(date.month, date.day, weekdayOf(date));

  /// 「2026年11月13日（金）」の形。
  String yearMonthDayWeekdayOf(JstDate date) =>
      yearMonthDayWeekday(date.year, date.month, date.day, weekdayOf(date));

  /// 「10:00〜11:00」の形。[startAt] から [minutes] 分の時間（日本時間）。
  String timeRangeOf(DateTime startAt, int minutes) => timeRange(
    formatTime(JstTime.fromInstant(startAt)),
    formatTime(JstTime.fromInstant(startAt.add(Duration(minutes: minutes)))),
  );

  /// 表の上の年月（#33 要件 30）。
  String yearMonthOf(YearMonthRange range) {
    if (range.spansYears) {
      return yearMonthSpanYears(
        range.startYear,
        range.startMonth,
        range.endYear,
        range.endMonth,
      );
    }
    if (range.spansMonths) {
      return yearMonthSpan(range.startYear, range.startMonth, range.endMonth);
    }
    return yearMonth(range.startYear, range.startMonth);
  }
}

/// 「10:00」「9:30」の形の時刻。
String formatTime(JstTime time) =>
    '${time.hour}:${time.minute.toString().padLeft(2, '0')}';

const _weekdayKeys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
