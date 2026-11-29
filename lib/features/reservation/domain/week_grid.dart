import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_week.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';

/// 日時選択の週の表（#33 要件 28〜35、技術的な決定 4）。
class WeekGrid {
  const WeekGrid._({
    required this.dates,
    required this.times,
    required this.marks,
    required this.closedDays,
    required this.callOnlyDays,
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
      closedDays: [for (final date in dates) availability.isClosedOn(date)],
      callOnlyDays: [
        for (final date in dates) availability.period.isCallOnlyDay(date),
      ],
    );
  }

  /// 列の日付（7 日）。
  final List<JstDate> dates;

  /// 行の時刻（予約枠の間隔の刻み）。営業する日のない週は空。
  final List<JstTime> times;

  /// ます目の印。`marks[行][列]`。
  final List<List<SlotMark>> marks;

  /// 列の日がお休み（定休日・休業日）か。`closedDays[列]`。お休みの列の
  /// ます目（印はどれも [SlotMark.notAccepting]）は「休」で出す。
  final List<bool> closedDays;

  /// 列の日が、当日予約を受け付けないときの今日（予約はお電話で受ける日）か。
  /// `callOnlyDays[列]`。見出しを「今日」にする。
  final List<bool> callOnlyDays;

  /// この 7 日に ○ が 1 つでもあるか（電話の印は数えない）。
  bool get hasAvailable => marks.any((row) => row.contains(SlotMark.available));

  /// この 7 日に電話の印（当日予約を受け付けないときの今日の空き）が 1 つでもあるか。
  bool get hasCallToBook =>
      marks.any((row) => row.contains(SlotMark.callToBook));

  /// 行の範囲（#33 要件 34）。その 7 日のうち表に出す営業する日（予約できる期間内の
  /// 日と、当日予約を受け付けないときの今日）の中で、いちばん早い開始時刻から、
  /// 予約枠の間隔（#112 要件 8・15）おきに、いちばん遅い終了時刻の前まで。
  ///
  /// 開始時刻が間隔の区切りからずれている日（60 分の間隔で 10:30 開店など）が
  /// あっても、その日の枠が表に出るよう、各日の予約枠の開始時刻も行に足す。
  static List<JstTime> _rowTimes(
    List<JstDate> dates,
    SlotAvailability availability,
  ) {
    final accepting = [
      for (final date in dates) ?availability.shownHoursOf(date),
    ];
    if (accepting.isEmpty) return const [];
    final earliest = accepting
        .map((hours) => hours.openTime)
        .reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
    final latest = accepting
        .map((hours) => hours.closeTime)
        .reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    final interval = availability.slotIntervalMinutes;
    return {
      ...slotStartsBetween(earliest, latest, intervalMinutes: interval),
      for (final hours in accepting)
        ...slotStartsBetween(
          hours.openTime,
          hours.closeTime,
          intervalMinutes: interval,
        ),
    }.toList()..sort();
  }
}
