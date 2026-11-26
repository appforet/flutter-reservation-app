import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/reservation/domain/slot_minutes.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

/// 今日（日本時間）の空きの予約枠の開始時刻を、早い順に返す
/// （#87 要件 27・28、技術的な決定 9）。
///
/// [openSlotStartsOn] に、[clock] の今の時刻と、その日本時間の今日を渡したもの
/// （時計は 1 回だけ読み、日付と比べる時刻をそろえる）。ホームの
/// 「今日の空き時間」は開始時刻を、管理者のホームの「本日の空きの枠数」はその数を出す。
List<DateTime> todayOpenSlotStarts({
  required Clock clock,
  required BusinessHours hours,
  required Set<JstDate> closedDates,
  required Iterable<DateTime> occupiedSlotStarts,
}) {
  final now = clock.now();
  return openSlotStartsOn(
    date: JstDate.fromInstant(now),
    now: now,
    hours: hours,
    closedDates: closedDates,
    occupiedSlotStarts: occupiedSlotStarts,
  );
}

/// [date]（日本時間）の空きの予約枠の開始時刻を、早い順に返す
/// （#87 要件 27、技術的な決定 9。スタッフの予約一覧の「空き N枠」）。
///
/// メニューを選ばずに、30 分の予約枠ごとに数える。予約枠は、日時選択と同じく
/// 営業時間の開始時刻から 30 分おきに並ぶ（[slotStartsBetween]）。そのうち、
/// 占有の記録と重ならず、開始時刻が今（[now]）より後のものを空きとする。
/// そのため、今日より後の日は営業時間内の空いた予約枠がすべて入り、今日より前の日は
/// 0 になる（予約できないため）。休業日（[closedDates]）・定休日は 0。
///
/// 予約を受け付ける担当者がいないときは、呼ぶ側が [BusinessHours.allClosed] を渡す
/// （空き枠の判定と同じ）。
List<DateTime> openSlotStartsOn({
  required JstDate date,
  required DateTime now,
  required BusinessHours hours,
  required Set<JstDate> closedDates,
  required Iterable<DateTime> occupiedSlotStarts,
}) {
  final dayHours = closedDates.contains(date) ? null : hours.of(date);
  if (dayHours == null) return const [];
  const slot = Duration(minutes: slotMinutes);
  bool isOccupied(DateTime start) => occupiedSlotStarts.any(
    (occupied) =>
        occupied.isBefore(start.add(slot)) &&
        start.isBefore(occupied.add(slot)),
  );
  return [
    for (final time in slotStartsBetween(dayHours.openTime, dayHours.closeTime))
      if (date.at(time) case final start
          when start.isAfter(now) && !isOccupied(start))
        start,
  ];
}
