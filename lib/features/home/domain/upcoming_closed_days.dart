import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/domain/closed_days.dart';

/// お店の画面の臨時休業に出す休業日の範囲。「今日」から「今日の 30 日後」まで
/// （両端を含む、#33 要件 10）。
///
/// 日数は [upcomingClosedDaysAhead]（予約を受け付ける期間とは別に持つ）。管理者の
/// ホームの本日の空きの枠数の休業日の購読も、この範囲を使う（`todayClosedDatesSource`）。
@immutable
class UpcomingClosedDays {
  const UpcomingClosedDays._(this.from);

  /// 現在時刻 [now]（時計から得る）から求める。今日は日本時間の日付で決める。
  factory UpcomingClosedDays.at(DateTime now) =>
      UpcomingClosedDays._(JstDate.fromInstant(now));

  /// 最初の日（今日）。
  final JstDate from;

  /// 最後の日（今日の 30 日後）。
  JstDate get to => from.addDays(upcomingClosedDaysAhead);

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
      other is UpcomingClosedDays && other.from == from;

  @override
  int get hashCode => from.hashCode;
}
