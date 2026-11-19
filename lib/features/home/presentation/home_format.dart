import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_format.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// ホームで使う文言の形。文言は ARB から作る。
extension HomeFormat on AppLocalizations {
  /// 休業日の 1 行「11月25日（水）はお休みです」（#33 要件 10）。
  String closedDayNoticeOf(JstDate date) =>
      closedDayNotice(monthDayWeekdayOf(date));
}
