import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';

/// お店の画面の臨時休業に出す休業日の範囲。「今日」から「今日の 30 日後」まで
/// （両端を含む、#33 要件 10）。
///
/// 予約できる期間（[BookingPeriod]、翌日〜今日の 30 日後）に今日を足した範囲
/// なので、[BookingPeriod] から作る。「30 日」は [BookingPeriod.daysAhead] の
/// 1 か所だけで持ち、予約できる期間とずれないようにする。
@immutable
class UpcomingClosedDays {
  const UpcomingClosedDays._(this._period);

  /// 現在時刻 [now]（時計から得る）から求める。今日は日本時間の日付で決める。
  factory UpcomingClosedDays.at(DateTime now) =>
      UpcomingClosedDays._(BookingPeriod.at(now));

  final BookingPeriod _period;

  /// 最初の日（今日）。
  JstDate get from => _period.today;

  /// 最後の日（今日の 30 日後。予約できる期間の最後の日と同じ）。
  JstDate get to => _period.last;

  /// [closedDates] のうち、この範囲に入る日を早い順に並べる。
  ///
  /// リポジトリの購読も同じ範囲で絞るが、範囲の決まり（今日と 30 日後を含み、
  /// 昨日と 31 日後を含まない）をこの関数だけで確かめられるよう、ここでも絞る。
  List<JstDate> pick(Iterable<JstDate> closedDates) => [
    for (final date in closedDates)
      if (!date.isBefore(from) && !date.isAfter(to)) date,
  ]..sort();

  @override
  bool operator ==(Object other) =>
      other is UpcomingClosedDays && other._period == _period;

  @override
  int get hashCode => _period.hashCode;
}
