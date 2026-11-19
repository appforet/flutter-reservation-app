import 'package:reservation_app/core/time/jst.dart';

/// 「過去の日付」を決めるための今日（日本時間の日付）。現在時刻 [now] から求める。
JstDate closedDaysTodayOf(DateTime now) => JstDate.fromInstant(now);

/// [date] を休業日に追加できるか（要件 50）。過去の日付（今日より前）は追加できない。
/// 今日は追加できる。
bool canAddClosedDate(JstDate date, {required JstDate today}) =>
    !date.isBefore(today);

/// 休業日を、早い順に並べる。
List<JstDate> sortedClosedDates(Set<JstDate> dates) => [...dates]..sort();
