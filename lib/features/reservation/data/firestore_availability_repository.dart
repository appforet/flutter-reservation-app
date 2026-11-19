import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/reservation/domain/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
import 'package:reservation_app/features/reservation/domain/staff_member.dart';

/// [AvailabilityRepository] を Firestore で実装したもの。
class FirestoreAvailabilityRepository implements AvailabilityRepository {
  FirestoreAvailabilityRepository({
    required FirebaseFirestore firestore,
    required AppLogger logger,
  }) : _firestore = firestore,
       _logger = logger;

  final FirebaseFirestore _firestore;
  final AppLogger _logger;

  @override
  Stream<StaffMember?> watchAssignedStaffMember({required String storeId}) =>
      _firestore
          .collection('stores/$storeId/staffMembers')
          .where('isActive', isEqualTo: true)
          .snapshots()
          .map(
            (snapshot) => assignedStaffMemberFromFirestore([
              for (final doc in snapshot.docs) (id: doc.id, data: doc.data()),
            ]),
          );

  @override
  Stream<List<OccupiedSlot>> watchOccupiedSlots({
    required String storeId,
    required String staffMemberId,
    required DateTime from,
    required DateTime to,
  }) => _firestore
      .collection('stores/$storeId/staffMembers/$staffMemberId/slots')
      .where('startAt', isGreaterThanOrEqualTo: Timestamp.fromDate(from))
      .where('startAt', isLessThan: Timestamp.fromDate(to))
      .snapshots()
      .map(
        (snapshot) => occupiedSlotsFromFirestore([
          for (final doc in snapshot.docs) (id: doc.id, data: doc.data()),
        ], onInvalid: _logger.error),
      );
}

/// `isActive` の担当者のドキュメントから、予約を受け付ける担当者を選ぶ。
///
/// MVP では 1 人。万一複数いても毎回同じ人になるよう、ID の順で先頭を選ぶ。
/// 表示名が読めなくても、予約の受け付けには ID だけで足りるので外さない。
StaffMember? assignedStaffMemberFromFirestore(
  List<({String id, Map<String, Object?> data})> docs,
) {
  if (docs.isEmpty) return null;
  final first = docs.reduce((a, b) => a.id.compareTo(b.id) <= 0 ? a : b);
  return StaffMember(
    id: first.id,
    displayName: switch (first.data['displayName']) {
      final String name => name,
      _ => '',
    },
  );
}

/// 占有の記録のドキュメントを [OccupiedSlot] にする。
///
/// `startAt` の読めない記録は、どの時間を埋めているか分からないので外し、
/// [onInvalid] に知らせる。予約 ID が読めなくても、時間は埋まっているものとして残す。
List<OccupiedSlot> occupiedSlotsFromFirestore(
  List<({String id, Map<String, Object?> data})> docs, {
  void Function(String message) onInvalid = _ignore,
}) {
  final result = <OccupiedSlot>[];
  for (final doc in docs) {
    final startAt = doc.data['startAt'];
    if (startAt is! Timestamp) {
      onInvalid('占有の記録 ${doc.id} の startAt が読めないので、外します');
      continue;
    }
    result.add(
      OccupiedSlot(
        startAt: startAt.toDate().toUtc(),
        reservationId: switch (doc.data['reservationId']) {
          final String id => id,
          _ => '',
        },
      ),
    );
  }
  return result;
}

void _ignore(String message) {}
