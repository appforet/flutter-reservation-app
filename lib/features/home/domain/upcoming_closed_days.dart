import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:reservation_app/core/time/jst.dart';

/// ホームの営業時間の下に出す休業日の範囲。「今日」から「今日の 30 日後」まで
/// （両端を含む、#33 要件 10）。予約できる期間（翌日から）と違い、今日も入る。
@immutable
class UpcomingClosedDays {
  const UpcomingClosedDays._(this.from);

  /// 現在時刻 [now]（時計から得る）から求める。今日は日本時間の日付で決める。
  factory UpcomingClosedDays.at(DateTime now) =>
      UpcomingClosedDays._(JstDate.fromInstant(now));

  /// 今日から何日後までを出すか。
  static const daysAhead = 30;

  /// 最初の日（今日）。
  final JstDate from;

  /// 最後の日（今日の 30 日後）。
  JstDate get to => from.addDays(daysAhead);

  /// [closedDates] のうち、この範囲に入る日を早い順に並べる。
  List<JstDate> pick(Iterable<JstDate> closedDates) => [
    for (final date in closedDates)
      if (!date.isBefore(from) && !date.isAfter(to)) date,
  ]..sort();

  @override
  bool operator ==(Object other) =>
      other is UpcomingClosedDays && other.from == from;

  @override
  int get hashCode => from.hashCode;
}
