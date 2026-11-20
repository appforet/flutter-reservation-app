import 'package:reservation_app/features/reservation/domain/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
import 'package:reservation_app/features/reservation/domain/staff_member.dart';

import 'fake_value_stream.dart';

/// 初期データの担当者。
const seedStaffMember = StaffMember(id: 'incho', displayName: '院長');

/// 手書きの偽物の担当者と占有の記録。占有の記録を流し直せる。
class FakeAvailabilityRepository implements AvailabilityRepository {
  FakeAvailabilityRepository({
    StaffMember? staffMember = seedStaffMember,
    List<OccupiedSlot> slots = const [],
  }) : staff = FakeValueStream(staffMember),
       occupied = FakeValueStream(slots);

  final FakeValueStream<StaffMember?> staff;
  final FakeValueStream<List<OccupiedSlot>> occupied;

  /// 占有の記録を購読した担当者の ID。
  final watchedStaffMemberIds = <String>[];

  @override
  Stream<StaffMember?> watchAssignedStaffMember({required String storeId}) =>
      staff.stream();

  @override
  Stream<List<OccupiedSlot>> watchOccupiedSlots({
    required String storeId,
    required String staffMemberId,
    required DateTime from,
    required DateTime to,
  }) {
    watchedStaffMemberIds.add(staffMemberId);
    return occupied.stream().map(
      (slots) => [
        for (final slot in slots)
          if (!slot.startAt.isBefore(from) && slot.startAt.isBefore(to)) slot,
      ],
    );
  }

  /// [startAt] から [minutes] 分を、[reservationId] の予約で埋める（30 分ずつ）。
  void book(DateTime startAt, int minutes, {String reservationId = 'r'}) {
    occupied.emit([
      ...occupied.value,
      for (var m = 0; m < minutes; m += 30)
        OccupiedSlot(
          startAt: startAt.add(Duration(minutes: m)),
          reservationId: reservationId,
        ),
    ]);
  }

  /// [reservationId] の予約が埋めていた時間を空ける（キャンセルで占有の記録を消す）。
  void release(String reservationId) {
    occupied.emit([
      for (final slot in occupied.value)
        if (slot.reservationId != reservationId) slot,
    ]);
  }
}
