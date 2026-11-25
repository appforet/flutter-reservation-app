import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 予約の画面だけで使う表示の形。文言は ARB から作る。
///
/// 日付・時刻の表示の形（「11月20日（金）」「10:00」など）は、ホームでも使うので
/// `core/time/jst_format.dart` に置く。
extension ReservationFormat on AppLocalizations {
  /// 表の上の、表の 7 日の範囲（「2026年 11月23日〜29日」、デザイン案 BookDate）。
  /// 月・年をまたぐときは、終わりの日にも月・年を付ける。
  String weekRangeOf(List<JstDate> dates) {
    final first = dates.first;
    final last = dates.last;
    if (first.year != last.year) {
      return weekRangeSpanYears(
        first.year,
        first.month,
        first.day,
        last.year,
        last.month,
        last.day,
      );
    }
    if (first.month != last.month) {
      return weekRangeSpanMonths(
        first.year,
        first.month,
        first.day,
        last.month,
        last.day,
      );
    }
    return weekRange(first.year, first.month, first.day, last.day);
  }
}
