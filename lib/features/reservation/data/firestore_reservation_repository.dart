import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write_error.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_repository.dart';

/// [ReservationRepository] を Firestore で実装したもの。
class FirestoreReservationRepository implements ReservationRepository {
  FirestoreReservationRepository({
    required FirebaseFirestore firestore,
    required AppLogger logger,
  }) : _firestore = firestore,
       _logger = logger;

  final FirebaseFirestore _firestore;
  final AppLogger _logger;

  @override
  Future<List<Reservation>> fetchCustomerReservations({
    required String storeId,
    required String customerUid,
  }) async {
    try {
      final snapshot = await _firestore
          .collection('stores/$storeId/reservations')
          .where('customerUid', isEqualTo: customerUid)
          .get();
      return reservationsFromFirestore([
        for (final doc in snapshot.docs) (id: doc.id, data: doc.data()),
      ], onInvalid: _logger.error);
    } on Object catch (error) {
      throw mapFirestoreWriteError(error);
    }
  }

  @override
  Future<String> createReservation({
    required String storeId,
    required NewReservation reservation,
  }) async {
    final reservationRef = _firestore
        .collection('stores/$storeId/reservations')
        .doc();
    final slotsPath =
        'stores/$storeId/staffMembers/${reservation.staffMemberId}/slots';
    final slotRefs = [
      for (final start in reservation.slotStarts)
        _firestore.doc('$slotsPath/${slotIdOf(start)}'),
    ];
    // トランザクションの中で投げた例外は、Web では別の例外に包まれて届くことが
    // あるので、占有の記録がすでにあったことは、この印で伝える。
    var occupied = false;
    try {
      await _firestore.runTransaction((transaction) async {
        for (final slotRef in slotRefs) {
          if ((await transaction.get(slotRef)).exists) {
            occupied = true;
            throw const SlotConflictException();
          }
        }
        transaction.set(
          reservationRef,
          reservationToFirestore(reservation),
        );
        for (final (index, slotRef) in slotRefs.indexed) {
          transaction.set(slotRef, {
            'startAt': Timestamp.fromDate(reservation.slotStarts[index]),
            'reservationId': reservationRef.id,
          });
        }
      }, timeout: writeTimeout);
    } on Object catch (error) {
      if (occupied) throw SlotConflictException(error);
      throw mapFirestoreWriteError(error, permissionDeniedIsConflict: true);
    }
    return reservationRef.id;
  }
}

/// 占有の記録のドキュメント ID。30 分の開始時刻の Unix 時間の秒数（技術的な決定 48）。
String slotIdOf(DateTime start) =>
    (start.millisecondsSinceEpoch ~/ 1000).toString();

/// 予約本体のドキュメントの中身（技術的な決定 47）。
///
/// 作るときは、キャンセルの項目（`cancelledAt`・`cancelledBy`）は書かない。
Map<String, Object?> reservationToFirestore(NewReservation reservation) => {
  'customerUid': reservation.customerUid,
  'customerName': reservation.customerName,
  'staffMemberId': reservation.staffMemberId,
  'menuId': reservation.menu.id,
  'menuName': reservation.menu.name,
  'durationMinutes': reservation.menu.durationMinutes,
  'priceYen': reservation.menu.priceYen,
  'startAt': Timestamp.fromDate(reservation.startAt),
  'endAt': Timestamp.fromDate(reservation.endAt),
  'status': ReservationStatus.booked.name,
  'createdAt': FieldValue.serverTimestamp(),
};

/// 予約のドキュメントを [Reservation] にする。
///
/// 読めない予約は外し、[onInvalid] に知らせる。
List<Reservation> reservationsFromFirestore(
  List<({String id, Map<String, Object?> data})> docs, {
  void Function(String message) onInvalid = _ignore,
}) {
  final result = <Reservation>[];
  for (final doc in docs) {
    final data = doc.data;
    final status = ReservationStatus.values.asNameMap()[data['status']];
    if (data case {
      'menuName': final String menuName,
      'durationMinutes': final int durationMinutes,
      'priceYen': final int priceYen,
      'startAt': final Timestamp startAt,
    } when status != null) {
      result.add(
        Reservation(
          id: doc.id,
          menuName: menuName,
          durationMinutes: durationMinutes,
          priceYen: priceYen,
          startAt: startAt.toDate().toUtc(),
          status: status,
        ),
      );
    } else {
      onInvalid('予約 ${doc.id} が読めないので、外します');
    }
  }
  return result;
}

void _ignore(String message) {}
