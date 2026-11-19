import 'package:reservation_app/features/reservation/domain/booking_week.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 予約の画面だけで使う表示の形。文言は ARB から作る。
///
/// 日付・時刻の表示の形（「11月20日（金）」「10:00」など）は、ホームでも使うので
/// `core/time/jst_format.dart` に置く。
extension ReservationFormat on AppLocalizations {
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
