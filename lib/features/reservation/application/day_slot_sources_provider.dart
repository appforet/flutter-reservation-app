import 'package:reservation_app/core/async/combine_async.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/open_slots.dart';
import 'package:reservation_app/features/reservation/domain/reservation_counts.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/closed_days.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'day_slot_sources_provider.g.dart';

/// ある日（日本時間）の空きの予約枠（[openSlotStartsOn]・[todayOpenSlotStarts]）を
/// 数えるのに使うもの。
typedef DaySlotSources = ({
  BusinessHours hours,
  Set<JstDate> closedDates,
  List<DateTime> occupiedSlotStarts,
});

/// [today]（日本時間の今日）の空きの予約枠を数えるのに使うもの
/// （#87 要件 27・28、技術的な決定 9）。
///
/// 営業時間・休業日（`store_settings/data`）と、担当者・今日の占有の記録
/// （`reservation/data`）を組み合わせる。空きは今の時刻で変わるので、ここでは数えず、
/// 画面が描くときに [todayOpenSlotStarts] に時計を渡して数える。
/// 予約を受け付ける担当者がいなければ、どの予約枠も空きにしない（空き枠の判定と同じ）。
///
/// 休業日は、お店の画面の臨時休業と同じ範囲（[todayClosedDatesSource]）で読み、
/// 今日の分だけの購読を別に作らない。
@riverpod
AsyncValue<DaySlotSources> todaySlotSources(Ref ref, JstDate today) =>
    _slotSources(
      ref,
      date: today,
      closedDatesSource: todayClosedDatesSource(today),
    );

/// [date]（日本時間）の空きの予約枠（[openSlotStartsOn]）を数えるのに使うもの
/// （スタッフの予約一覧の「空き N枠」、#87 要件 27、技術的な決定 9）。
///
/// [todaySlotSources] と同じものを、選んだ日について組み合わせる。休業日は、
/// その日を含む週（[reservationWeekOf]）の範囲で読む（週の日付の切り替えの「休」と
/// 同じ購読を使う）。空きは今の時刻で変わるので、ここでは数えない。
@riverpod
AsyncValue<DaySlotSources> daySlotSources(Ref ref, JstDate date) =>
    _slotSources(
      ref,
      date: date,
      closedDatesSource: weekClosedDatesSource(date),
    );

/// [date] の空きの予約枠を数えるのに使うものを組み合わせる。休業日は
/// [closedDatesSource] から読む（[date] を含む範囲を渡す）。
AsyncValue<DaySlotSources> _slotSources(
  Ref ref, {
  required JstDate date,
  required ClosedDatesBetweenProvider closedDatesSource,
}) {
  final hours = ref.watch(businessHoursProvider);
  final closed = ref.watch(closedDatesSource);
  final staff = ref.watch(assignedStaffMemberProvider);
  final slots = ref.watch(occupiedSlotsOnProvider(date));
  return combineAsync(
    [hours, closed, staff, slots],
    () => (
      hours: staff.requireValue == null
          ? BusinessHours.allClosed
          : hours.requireValue,
      closedDates: closed.requireValue,
      occupiedSlotStarts: [
        for (final slot in slots.requireValue) slot.startAt,
      ],
    ),
  );
}

/// [date] を含む週（月曜〜日曜、[reservationWeekOf]）の休業日の購読。スタッフの
/// 予約一覧の週の日付の切り替えと「空き N枠」が使う。読み直すときも、これを無効にする。
ClosedDatesBetweenProvider weekClosedDatesSource(JstDate date) {
  final week = reservationWeekOf(date);
  return closedDatesBetweenProvider(week.first, week.last);
}

/// 管理者のホームの本日の空きの枠数が読む休業日の購読（今日〜今日の 30 日後。お店の
/// 画面の休業日（`UpcomingClosedDays`、[upcomingClosedDaysAhead] 日）と同じ範囲なので、
/// 同じ購読を使う）。読み直すときも、これを無効にする。
ClosedDatesBetweenProvider todayClosedDatesSource(JstDate today) =>
    closedDatesBetweenProvider(
      today,
      today.addDays(upcomingClosedDaysAhead),
    );
