import 'dart:math' as math;

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_week.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/reservation/domain/slot_minutes.dart';

part 'week_grid.freezed.dart';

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

  /// [dates]（早い順）の最初の日と最後の日の年月。
  factory YearMonthRange.ofDates(List<JstDate> dates) => YearMonthRange(
    startYear: dates.first.year,
    startMonth: dates.first.month,
    endYear: dates.last.year,
    endMonth: dates.last.month,
  );

  /// 7 日が月をまたぐか（「2026年11月〜12月」）。
  bool get spansMonths => startYear != endYear || startMonth != endMonth;

  /// 7 日が年をまたぐか（「2026年12月〜2027年1月」）。
  bool get spansYears => startYear != endYear;
}

/// 日時選択の週の表（#33 要件 28〜35、技術的な決定 4）。
class WeekGrid {
  const WeekGrid._({
    required this.dates,
    required this.times,
    required this.marks,
  });

  /// [week] の 7 日の表を、[availability] の判定で作る。
  factory WeekGrid.build({
    required BookingWeek week,
    required SlotAvailability availability,
  }) {
    final dates = week.dates;
    final times = _rowTimes(dates, availability);
    return WeekGrid._(
      dates: dates,
      times: times,
      marks: [
        for (final time in times)
          [for (final date in dates) availability.markAt(date, time)],
      ],
    );
  }

  /// 列の日付（7 日）。
  final List<JstDate> dates;

  /// 行の時刻（30 分刻み）。営業する日のない週は空。
  final List<JstTime> times;

  /// ます目の印。`marks[行][列]`。
  final List<List<SlotMark>> marks;

  /// この 7 日に ○ が 1 つでもあるか。
  bool get hasAvailable => marks.any((row) => row.contains(SlotMark.available));

  /// 表の上に出す年月の範囲。
  YearMonthRange get yearMonth => YearMonthRange.ofDates(dates);

  /// 行の範囲（#33 要件 34）。その 7 日のうち予約できる期間内で営業する日の中で、
  /// いちばん早い開始時刻から、いちばん遅い終了時刻の 30 分前まで。
  static List<JstTime> _rowTimes(
    List<JstDate> dates,
    SlotAvailability availability,
  ) {
    int? first;
    int? end;
    for (final date in dates) {
      final hours = availability.acceptingHoursOf(date);
      if (hours == null) continue;
      final open = hours.openTime.minutesSinceMidnight;
      final close = hours.closeTime.minutesSinceMidnight;
      first = first == null ? open : math.min(first, open);
      end = end == null ? close : math.max(end, close);
    }
    if (first == null || end == null) return const [];
    return [
      for (var minutes = first; minutes < end; minutes += slotMinutes)
        JstTime.fromMinutes(minutes),
    ];
  }
}
