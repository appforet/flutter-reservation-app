import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/reservation/data/firestore_availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
import 'package:reservation_app/features/reservation/domain/staff_member.dart';

void main() {
  final start = DateTime.utc(2026, 11, 13, 1);

  test('占有の記録を写し、startAt の読めない記録は外す。予約 ID が読めなくても時間は埋まったまま', () {
    final invalid = <String>[];
    final slots = occupiedSlotsFromFirestore([
      (
        id: '1794535200',
        data: {'startAt': Timestamp.fromDate(start), 'reservationId': 'r1'},
      ),
      (id: 'broken', data: {'startAt': '2026-11-13', 'reservationId': 'r2'}),
      (id: 'no-reservation', data: {'startAt': Timestamp.fromDate(start)}),
    ], onInvalid: invalid.add);

    expect(slots, [
      OccupiedSlot(startAt: start, reservationId: 'r1'),
      OccupiedSlot(startAt: start, reservationId: ''),
    ]);
    expect(slots.first.startAt.isUtc, isTrue);
    expect(invalid, hasLength(1));
  });

  test('isActive の担当者のうち、ID の順で先頭の 1 人を選ぶ。いなければ null', () {
    expect(
      assignedStaffMemberFromFirestore([
        (id: 'zz', data: {'displayName': '副院長'}),
        (id: 'incho', data: {'displayName': '院長'}),
      ]),
      const StaffMember(id: 'incho', displayName: '院長'),
    );
    expect(assignedStaffMemberFromFirestore([]), isNull);
  });
}
