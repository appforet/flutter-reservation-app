import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:reservation_app/core/time/jst.dart';

/// 予約できる期間。「翌日」から「今日の 30 日後」まで（要件 18）。当日は入らない。
@immutable
class BookingPeriod {
  const BookingPeriod._(this.today);

  /// [today]（日本時間の今日）から求める。
  factory BookingPeriod.from(JstDate today) => BookingPeriod._(today);

  /// 現在時刻 [now] から求める。今日は日本時間の日付で決める。
  factory BookingPeriod.at(DateTime now) =>
      BookingPeriod._(JstDate.fromInstant(now));

  /// 今日から何日後までを予約できるか。
  static const daysAhead = 30;

  final JstDate today;

  /// 最初の日（翌日）。
  JstDate get first => today.addDays(1);

  /// 最後の日（今日の 30 日後）。
  JstDate get last => today.addDays(daysAhead);

  bool contains(JstDate date) => !date.isBefore(first) && !date.isAfter(last);

  /// 期間の日付を、早い順にすべて並べる。
  List<JstDate> get dates => [
    for (var day = first; !day.isAfter(last); day = day.addDays(1)) day,
  ];

  @override
  bool operator ==(Object other) =>
      other is BookingPeriod && other.today == today;

  @override
  int get hashCode => today.hashCode;
}
