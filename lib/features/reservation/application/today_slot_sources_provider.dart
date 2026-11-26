import 'package:reservation_app/core/async/combine_async.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/today_open_slots.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'today_slot_sources_provider.g.dart';

/// 今日の空きの予約枠（[todayOpenSlotStarts]）を数えるのに使うもの。
typedef TodaySlotSources = ({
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
@riverpod
AsyncValue<TodaySlotSources> todaySlotSources(Ref ref, JstDate today) {
  final hours = ref.watch(businessHoursProvider);
  final closed = ref.watch(closedDatesBetweenProvider(today, today));
  final staff = ref.watch(assignedStaffMemberProvider);
  final slots = ref.watch(occupiedSlotsOnProvider(today));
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
