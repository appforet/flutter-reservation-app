import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/reservation/domain/slot_minutes.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

/// 今日（日本時間）の空きの予約枠の開始時刻を、早い順に返す
/// （#87 要件 27・28、技術的な決定 9）。
///
/// [openSlotStartsOn] に、[clock] の今の時刻と、その日本時間の今日を渡したもの
/// （時計は 1 回だけ読み、日付と比べる時刻をそろえる）。ホームの
/// 「今日の空き時間」は開始時刻を、管理者のホームの「本日の空きの枠数」はその数を出す。
/// 当日予約の締切 [sameDayCutoffHours] と予約枠の間隔 [slotIntervalMinutes] は、
/// [openSlotStartsOn] のとおりに数える。
List<DateTime> todayOpenSlotStarts({
  required Clock clock,
  required BusinessHours hours,
  required Set<JstDate> closedDates,
  required Iterable<DateTime> occupiedSlotStarts,
  required int? sameDayCutoffHours,
  required int slotIntervalMinutes,
}) {
  final now = clock.now();
  return openSlotStartsOn(
    date: JstDate.fromInstant(now),
    now: now,
    hours: hours,
    closedDates: closedDates,
    occupiedSlotStarts: occupiedSlotStarts,
    sameDayCutoffHours: sameDayCutoffHours,
    slotIntervalMinutes: slotIntervalMinutes,
  );
}

/// [date]（日本時間）の空きの予約枠の開始時刻を、早い順に返す
/// （#87 要件 27、技術的な決定 9。スタッフの予約一覧の「空き N枠」）。
///
/// メニューを選ばずに、予約枠ごとに数える。予約枠は、日時選択と同じく営業時間の
/// 開始時刻から予約枠の間隔 [slotIntervalMinutes] おきに並ぶ（[slotStartsBetween]、
/// #112 要件 18）。そのうち、開始時刻からの 30 分（[slotMinutes]、いちばん短い
/// メニューの所要時間）に占有の記録がなく、開始時刻が今（[now]）より後のものを
/// 空きとする。間隔が 60 分でも、後ろの 30 分は見ない（30 分のメニューなら予約
/// できるため。前の間隔で入った予約が後ろの 30 分にかかっていても数える）。
/// そのため、今日より後の日は営業時間内の空いた予約枠がすべて入り、今日より前の日は
/// 0 になる（予約できないため）。休業日（[closedDates]）・定休日は 0。
///
/// 当日予約を受け付ける（[sameDayCutoffHours] が `null` でない）ときは、開始時刻が
/// 「[now]＋締切の時間」より後のものだけを空きとする（締切を過ぎた予約枠は、
/// 予約できないので数えない。#112 要件 18。境目は、日時選択の
/// `BookingPeriod.acceptsStartAt` と同じ [sameDayCutoffBoundary]）。受け付けない
/// とき（`null`）は、今までどおり [now] より後のものを数える（お電話で受ける予約枠
/// として出す）。
///
/// 予約を受け付ける担当者がいないときは、呼ぶ側が [BusinessHours.allClosed] を渡す
/// （空き枠の判定と同じ）。
List<DateTime> openSlotStartsOn({
  required JstDate date,
  required DateTime now,
  required BusinessHours hours,
  required Set<JstDate> closedDates,
  required Iterable<DateTime> occupiedSlotStarts,
  required int? sameDayCutoffHours,
  required int slotIntervalMinutes,
}) {
  final dayHours = closedDates.contains(date) ? null : hours.of(date);
  if (dayHours == null) return const [];
  const slot = Duration(minutes: slotMinutes);
  // この時刻と同じか前に始まる予約枠は数えない。
  final notAfter = sameDayCutoffHours == null
      ? now
      : sameDayCutoffBoundary(now, cutoffHours: sameDayCutoffHours);
  bool isOccupied(DateTime start) => occupiedSlotStarts.any(
    (occupied) =>
        occupied.isBefore(start.add(slot)) &&
        start.isBefore(occupied.add(slot)),
  );
  return [
    for (final time in slotStartsBetween(
      dayHours.openTime,
      dayHours.closeTime,
      intervalMinutes: slotIntervalMinutes,
    ))
      if (date.at(time) case final start
          when start.isAfter(notAfter) && !isOccupied(start))
        start,
  ];
}
