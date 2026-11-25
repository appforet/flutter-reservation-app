import 'package:reservation_app/core/async/combine_async.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'slot_availability_providers.g.dart';

/// 予約できる期間（翌日〜今日の 30 日後）。
///
/// 日時選択が開いている間は同じ値を使い、閉じると捨てる。開いたまま日本時間の
/// 日付が変わったときは、日時選択の画面がこれを読み直させる
/// （当日になった日を予約できるままにしない）。
@riverpod
BookingPeriod bookingPeriod(Ref ref) =>
    BookingPeriod.at(ref.watch(clockProvider).now());

/// 所要時間 [durationMinutes] のメニューの空き枠の判定（#33 要件 38-1）。
///
/// 営業時間・休業日（`store_settings/data`）と、担当者・占有の記録（`reservation/data`）を
/// 組み合わせる。予約できる期間の全部の占有・営業時間・休業日をまとめて購読する
/// ので、週を切り替えても読み直さない。どれかが更新されると、判定を作り直す。
@riverpod
AsyncValue<SlotAvailability> slotAvailability(Ref ref, int durationMinutes) {
  final period = ref.watch(bookingPeriodProvider);
  final sources = (
    hours: ref.watch(businessHoursProvider),
    closed: ref.watch(closedDatesProvider(period)),
    staff: ref.watch(assignedStaffMemberProvider),
    slots: ref.watch(occupiedSlotsProvider(period)),
  );
  // 担当者が替わって占有の記録を読み直しているときなどは、前の値を組み合わせて
  // 表を作らず、読み込み中にする。
  return combineAsync(
    [sources.hours, sources.closed, sources.staff, sources.slots],
    () => SlotAvailability(
      period: period,
      // 予約を受け付ける担当者がいなければ、どの日も受け付けない。
      hours: sources.staff.requireValue == null
          ? BusinessHours.allClosed
          : sources.hours.requireValue,
      closedDates: sources.closed.requireValue,
      occupiedSlotStarts: [
        for (final slot in sources.slots.requireValue) slot.startAt,
      ],
      durationMinutes: durationMinutes,
    ),
  );
}
