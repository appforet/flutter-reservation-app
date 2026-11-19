import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/features/reservation/domain/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
import 'package:reservation_app/features/reservation/domain/staff_member.dart';

/// [AvailabilityRepository] を Firestore で実装したもの。
class FirestoreAvailabilityRepository implements AvailabilityRepository {
  FirestoreAvailabilityRepository({required FirebaseFirestore firestore})
    : _firestore = firestore;

  final FirebaseFirestore _firestore;

  @override
  Stream<StaffMember?> watchAssignedStaffMember({required String storeId}) =>
      _firestore
          .collection('stores/$storeId/staffMembers')
          .where('isActive', isEqualTo: true)
          .snapshots()
          .map((snapshot) {
            if (snapshot.docs.isEmpty) return null;
            // MVP では 1 人。万一複数いても毎回同じ人になるよう、ID の順で先頭を選ぶ。
            final doc =
                (snapshot.docs.toList()..sort((a, b) => a.id.compareTo(b.id)))
                    .first;
            return StaffMember(
              id: doc.id,
              displayName: doc.data()['displayName']! as String,
            );
          });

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
        (snapshot) => [
          for (final doc in snapshot.docs)
            OccupiedSlot(
              startAt: (doc.data()['startAt']! as Timestamp).toDate().toUtc(),
              reservationId: doc.data()['reservationId']! as String,
            ),
        ],
      );
}
