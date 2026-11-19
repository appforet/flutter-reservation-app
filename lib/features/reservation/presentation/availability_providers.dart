import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_repository.dart';
import 'package:reservation_app/features/reservation/domain/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/reservation/domain/staff_member.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/store_settings_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'availability_providers.g.dart';

/// 公開中のメニュー（追加した順）。
@Riverpod(retry: noRetry)
Stream<List<Menu>> publishedMenus(Ref ref) => ref
    .watch(menuRepositoryProvider)
    .watchPublishedMenus(storeId: ref.watch(storeIdProvider));

/// 予約できる期間（翌日〜今日の 30 日後）。
///
/// 日時選択が開いている間は同じ値を使い、閉じると捨てる。開いたまま日本時間の
/// 日付が変わったときは、日時選択の画面がこれを読み直させる
/// （当日になった日を予約できるままにしない）。
@riverpod
BookingPeriod bookingPeriod(Ref ref) =>
    BookingPeriod.at(ref.watch(clockProvider).now());

/// 営業時間。
@Riverpod(retry: noRetry)
Stream<BusinessHours> businessHours(Ref ref) => ref
    .watch(storeSettingsRepositoryProvider)
    .watchBusinessHours(storeId: ref.watch(storeIdProvider));

/// [period] の休業日。
@Riverpod(retry: noRetry)
Stream<Set<JstDate>> closedDates(Ref ref, BookingPeriod period) => ref
    .watch(storeSettingsRepositoryProvider)
    .watchClosedDates(
      storeId: ref.watch(storeIdProvider),
      from: period.first,
      to: period.last,
    );

/// 予約を受け付ける担当者（MVP の 1 人）。
@Riverpod(retry: noRetry)
Stream<StaffMember?> assignedStaffMember(Ref ref) => ref
    .watch(availabilityRepositoryProvider)
    .watchAssignedStaffMember(storeId: ref.watch(storeIdProvider));

/// 担当者の、[period] の占有の記録。
@Riverpod(retry: noRetry)
Stream<List<OccupiedSlot>> occupiedSlots(Ref ref, BookingPeriod period) async* {
  final repository = ref.watch(availabilityRepositoryProvider);
  final storeId = ref.watch(storeIdProvider);
  final staff = await ref.watch(assignedStaffMemberProvider.future);
  if (staff == null) {
    yield const [];
    return;
  }
  yield* repository.watchOccupiedSlots(
    storeId: storeId,
    staffMemberId: staff.id,
    from: period.first.at(const JstTime(0, 0)),
    to: period.last.addDays(1).at(const JstTime(0, 0)),
  );
}

/// 所要時間 [durationMinutes] のメニューの空き枠の判定（#33 要件 38-1）。
///
/// 予約できる期間の全部の占有・営業時間・休業日をまとめて購読するので、
/// 週を切り替えても読み直さない。どれかが更新されると、判定を作り直す。
@riverpod
AsyncValue<SlotAvailability> slotAvailability(Ref ref, int durationMinutes) {
  final period = ref.watch(bookingPeriodProvider);
  final sources = (
    hours: ref.watch(businessHoursProvider),
    closed: ref.watch(closedDatesProvider(period)),
    staff: ref.watch(assignedStaffMemberProvider),
    slots: ref.watch(occupiedSlotsProvider(period)),
  );
  final all = <AsyncValue<Object?>>[
    sources.hours,
    sources.closed,
    sources.staff,
    sources.slots,
  ];
  for (final value in all) {
    // 再試行で読み直している間は、失敗ではなく読み込み中として扱う。
    if (value.hasError && !value.isLoading) {
      return AsyncError(value.error!, value.stackTrace ?? StackTrace.empty);
    }
  }
  // 読み直している間（担当者が替わって、占有の記録を読み直しているときなど）は、
  // 前の値を組み合わせて表を作らず、読み込み中にする。Stream から次の値が
  // 届いただけ（リアルタイムの更新）のときは、読み込み中にはならない。
  if (all.any(
    (value) => value.isLoading || !value.hasValue || value.hasError,
  )) {
    return const AsyncLoading();
  }
  return AsyncData(
    SlotAvailability(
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

/// 空き枠の判定に使うものを、すべて読み直す（「再試行」）。
void retrySlotAvailability(WidgetRef ref) {
  final period = ref.read(bookingPeriodProvider);
  ref
    ..invalidate(businessHoursProvider)
    ..invalidate(closedDatesProvider(period))
    ..invalidate(assignedStaffMemberProvider)
    ..invalidate(occupiedSlotsProvider(period));
}
