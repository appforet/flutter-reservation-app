import 'dart:math' as math;

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';

/// 日時選択の表に出す 7 日（#33 要件 32・33、技術的な決定 5）。
///
/// 今日（[BookingPeriod.shownFirst]。当日予約を受け付けないときも今日）を 1 日目として、
/// 7 日ずつ区切る。
@immutable
class BookingWeek {
  const BookingWeek._(this.period, this.index);

  /// 最初の週（今日から 7 日）。
  factory BookingWeek.first(BookingPeriod period) => BookingWeek._(period, 0);

  /// 最後の週（期間の最後の日を含む週）。期間の外の日も含む。
  factory BookingWeek.last(BookingPeriod period) =>
      BookingWeek._(period, _lastIndex(period));

  /// [date] を含む週。期間の外の日なら、いちばん近い端の週にする。
  factory BookingWeek.containing(BookingPeriod period, JstDate date) {
    final offset = period.shownFirst.daysUntil(date);
    return BookingWeek._(
      period,
      (offset ~/ daysPerWeek).clamp(0, _lastIndex(period)),
    );
  }

  /// [index] 番目（最初の週が 0）の週。期間の外の番号なら、いちばん近い端の週にする。
  factory BookingWeek.at(BookingPeriod period, int index) =>
      BookingWeek._(period, index.clamp(0, _lastIndex(period)));

  static const daysPerWeek = 7;

  final BookingPeriod period;

  /// 何週目か（最初の週が 0）。
  final int index;

  /// この週の 7 日。期間の外の日も含む（その列は「-」になる）。
  List<JstDate> get dates {
    final start = period.shownFirst.addDays(index * daysPerWeek);
    return [for (var i = 0; i < daysPerWeek; i++) start.addDays(i)];
  }

  /// 「前の週」を押せるか。前の週に期間内の日があるときだけ押せる。
  bool get hasPrevious => index > 0;

  /// 「次の週」を押せるか。次の週に期間内の日があるときだけ押せる。
  bool get hasNext => index < _lastIndex(period);

  BookingWeek get previous => BookingWeek._(period, math.max(0, index - 1));

  BookingWeek get next =>
      BookingWeek._(period, math.min(_lastIndex(period), index + 1));

  /// 期間の最後の日を含む週の番号。
  static int _lastIndex(BookingPeriod period) =>
      _lastIndexOf(period.shownRange);

  static int _lastIndexOf(BookingDateRange range) =>
      range.first.daysUntil(range.last) ~/ daysPerWeek;

  /// 表に出す日付の範囲が [range]（[BookingPeriod.shownRange]）のとき、表に出す
  /// いちばん最後の日（最後の週の 7 日目。期間の外の日も含む）。休業日の購読の
  /// 範囲に使う。
  static JstDate lastShownDateOf(BookingDateRange range) =>
      range.first.addDays((_lastIndexOf(range) + 1) * daysPerWeek - 1);

  @override
  bool operator ==(Object other) =>
      other is BookingWeek && other.period == period && other.index == index;

  @override
  int get hashCode => Object.hash(period, index);

  @override
  String toString() => 'BookingWeek(${dates.first}〜)';
}
