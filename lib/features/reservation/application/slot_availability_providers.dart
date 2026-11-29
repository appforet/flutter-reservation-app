import 'package:reservation_app/core/async/combine_async.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'slot_availability_providers.g.dart';

/// 予約できる期間（#112 要件 9・10、技術的な決定 4）。予約の決まりの設定（予約を
/// 受け付ける期間・当日予約の締切）と、求めた時刻から決める。
///
/// 設定を読めないときは、既定の値では動かず、読み込みの失敗にする（#112 要件 20）。
/// 日時選択が開いている間は同じ値を使い、閉じると捨てる。開いたまま日本時間の日付が
/// 変わったとき（当日になった日を予約できるままにしない）と、確定で予約できる期間の外と
/// 分かって日時選択に戻すとき（締切を過ぎた今日の予約枠を ○ のまま残さない）は、
/// 画面がこれを読み直させる。設定が変わったときも、求め直す。
@riverpod
AsyncValue<BookingPeriod> bookingPeriod(Ref ref) {
  final clock = ref.watch(clockProvider);
  return ref
      .watch(bookingRulesProvider)
      .whenData(
        (rules) => BookingPeriod.at(
          clock.now(),
          daysAhead: rules.bookingDaysAhead,
          sameDayCutoffHours: rules.sameDayCutoffHours,
        ),
      );
}

/// 所要時間 [durationMinutes] のメニューの空き枠の判定（#33 要件 38-1）。
///
/// 予約できる期間と予約枠の間隔（予約の決まりの設定）、営業時間・休業日（`store_settings/data`）と、
/// 担当者・占有の記録（`reservation/data`）を組み合わせる。予約できる期間の全部の
/// 占有・営業時間・休業日をまとめて購読するので、週を切り替えても読み直さない。
/// どれかが更新されると、判定を作り直す。占有の記録と休業日は、期間の日付の範囲で
/// 購読する（期間を求め直しても、同じ日の範囲ならつなぎ直さない）。
@riverpod
AsyncValue<SlotAvailability> slotAvailability(Ref ref, int durationMinutes) {
  final period = ref.watch(bookingPeriodProvider);
  // 期間が決まるまでは、占有の記録・休業日の範囲も決まらない。範囲は表に出す日
  // （当日予約を受け付けないときも今日から）。
  final range = period.value?.shownRange;
  if (period.hasError && !period.isLoading) {
    return AsyncError(period.error!, period.stackTrace ?? StackTrace.empty);
  }
  if (range == null) return const AsyncLoading();
  final sources = (
    rules: ref.watch(bookingRulesProvider),
    hours: ref.watch(businessHoursProvider),
    closed: ref.watch(closedDatesProvider(range)),
    staff: ref.watch(assignedStaffMemberProvider),
    slots: ref.watch(occupiedSlotsProvider(range)),
  );
  // 担当者が替わって占有の記録を読み直しているときなどは、前の値を組み合わせて
  // 表を作らず、読み込み中にする。
  return combineAsync(
    [
      period,
      sources.rules,
      sources.hours,
      sources.closed,
      sources.staff,
      sources.slots,
    ],
    () => SlotAvailability(
      period: period.requireValue,
      // 予約を受け付ける担当者がいなければ、どの日も受け付けない。
      hours: sources.staff.requireValue == null
          ? BusinessHours.allClosed
          : sources.hours.requireValue,
      closedDates: sources.closed.requireValue,
      occupiedSlotStarts: [
        for (final slot in sources.slots.requireValue) slot.startAt,
      ],
      durationMinutes: durationMinutes,
      slotIntervalMinutes: sources.rules.requireValue.slotIntervalMinutes,
    ),
  );
}
