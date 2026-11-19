import 'dart:math' as math;

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';

part 'booking_week.freezed.dart';

/// 表の上に出す年月の範囲（#33 要件 30）。表示の文言は画面が ARB から作る。
@freezed
abstract class YearMonthRange with _$YearMonthRange {
  const factory YearMonthRange({
    required int startYear,
    required int startMonth,
    required int endYear,
    required int endMonth,
  }) = _YearMonthRange;
  const YearMonthRange._();

  /// 7 日が月をまたぐか（「2026年11月〜12月」）。
  bool get spansMonths => startYear != endYear || startMonth != endMonth;

  /// 7 日が年をまたぐか（「2026年12月〜2027年1月」）。
  bool get spansYears => startYear != endYear;
}

/// 日時選択の表に出す 7 日（#33 要件 32・33、技術的な決定 5）。
///
/// 予約できる期間の最初の日（翌日）を 1 日目として、7 日ずつ区切る。
@immutable
class BookingWeek {
  const BookingWeek._(this.period, this.index);

  /// 最初の週（翌日から 7 日）。
  factory BookingWeek.first(BookingPeriod period) => BookingWeek._(period, 0);

  /// [date] を含む週。期間の外の日なら、いちばん近い端の週にする。
  factory BookingWeek.containing(BookingPeriod period, JstDate date) {
    final offset = period.first.daysUntil(date);
    return BookingWeek._(
      period,
      (offset ~/ daysPerWeek).clamp(0, _lastIndex(period)),
    );
  }

  static const daysPerWeek = 7;

  final BookingPeriod period;

  /// 何週目か（最初の週が 0）。
  final int index;

  /// この週の 7 日。期間の外の日も含む（その列は「-」になる）。
  List<JstDate> get dates {
    final start = period.first.addDays(index * daysPerWeek);
    return [for (var i = 0; i < daysPerWeek; i++) start.addDays(i)];
  }

  /// 表の上に出す年月の範囲。最初の日と最後の日の年月。
  YearMonthRange get yearMonth {
    final dates = this.dates;
    return YearMonthRange(
      startYear: dates.first.year,
      startMonth: dates.first.month,
      endYear: dates.last.year,
      endMonth: dates.last.month,
    );
  }

  /// 「前の週へ」を押せるか。前の週に期間内の日があるときだけ押せる。
  bool get hasPrevious => index > 0;

  /// 「次の週へ」を押せるか。次の週に期間内の日があるときだけ押せる。
  bool get hasNext => index < _lastIndex(period);

  BookingWeek get previous => BookingWeek._(period, math.max(0, index - 1));

  BookingWeek get next =>
      BookingWeek._(period, math.min(_lastIndex(period), index + 1));

  /// 期間の最後の日を含む週の番号。
  static int _lastIndex(BookingPeriod period) =>
      period.first.daysUntil(period.last) ~/ daysPerWeek;

  @override
  bool operator ==(Object other) =>
      other is BookingWeek && other.period == period && other.index == index;

  @override
  int get hashCode => Object.hash(period, index);

  @override
  String toString() => 'BookingWeek(${dates.first}〜)';
}
