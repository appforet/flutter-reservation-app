import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 画面をまたいで使う、曜日・時刻の表示の形。文言は ARB から作る。
extension JstFormat on AppLocalizations {
  /// 曜日の 1 文字（「金」）。
  String weekdayOf(JstDate date) => weekdayNameOf(date.weekday);

  /// 曜日（`DateTime.monday`〜`DateTime.sunday`）の 1 文字。
  String weekdayNameOf(int weekday) =>
      weekdayShort(_weekdayKeys[weekday - DateTime.monday]);
}

/// 「10:00」「9:30」の形の時刻。
String formatTime(JstTime time) =>
    '${time.hour}:${time.minute.toString().padLeft(2, '0')}';

const _weekdayKeys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
