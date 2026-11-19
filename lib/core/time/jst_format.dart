import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 日本時間の日付・時刻の表示の形。文言は ARB から作る。
///
/// 予約の画面とホームの両方が使うので、どちらかの機能ではなく `core/` に置く。
extension JstFormat on AppLocalizations {
  /// 曜日の 1 文字（「金」）。
  String weekdayOf(JstDate date) => weekdayNameOf(date.weekday);

  /// 曜日（`DateTime.monday`〜`DateTime.sunday`）の 1 文字（「金」）。
  String weekdayNameOf(int weekday) => weekdayShort(_weekdayKeys[weekday - 1]);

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
}

/// 「10:00」「9:30」の形の時刻。
String formatTime(JstTime time) =>
    '${time.hour}:${time.minute.toString().padLeft(2, '0')}';

const _weekdayKeys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
