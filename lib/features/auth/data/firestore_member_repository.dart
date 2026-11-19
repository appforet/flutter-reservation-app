import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/features/auth/data/firebase_error_mapping.dart';
import 'package:reservation_app/features/auth/domain/member_repository.dart';
import 'package:reservation_app/features/auth/domain/user_role.dart';

/// [MemberRepository] を Firestore で実装したもの。
class FirestoreMemberRepository implements MemberRepository {
  FirestoreMemberRepository({required FirebaseFirestore firestore})
    : _firestore = firestore;

  final FirebaseFirestore _firestore;

  @override
  Stream<UserRole> watchRole({required String storeId, required String uid}) =>
      _firestore
          .doc('stores/$storeId/members/$uid')
          .snapshots()
          .map(
            (snapshot) => snapshot.data()?['role'] == 'staff'
                ? UserRole.staff
                : UserRole.customer,
          )
          .handleError(
            (Object error) => throw mapFirestoreReadError(error),
          );
}
