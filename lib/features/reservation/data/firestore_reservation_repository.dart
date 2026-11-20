import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/slot_minutes.dart';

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
  Stream<List<Reservation>> watchCustomerReservations({
    required String storeId,
    required String customerUid,
  }) => _firestore
      .collection('stores/$storeId/reservations')
      // 1 つの項目の条件だけなので、複合インデックスは要らない。並べ替えは画面の側で行う
      // （「これからの予約」と「過去の予約」で並び順が逆のため）。
      // ルールは、自分の予約だけを読むクエリにだけ許す（技術的な決定 6）。
      .where('customerUid', isEqualTo: customerUid)
      .snapshots()
      .map(
        (snapshot) => reservationsFromFirestore([
          for (final doc in snapshot.docs) (id: doc.id, data: doc.data()),
        ], onInvalid: _logger.error),
      );

  @override
  Future<List<Reservation>> fetchUpcomingReservations({
    required String storeId,
    required String customerUid,
    required DateTime now,
    required int limit,
  }) async {
    try {
      // 複合インデックス（customerUid・status・startAt）を使う（firestore.indexes.json）。
      final snapshot = await _firestore
          .collection('stores/$storeId/reservations')
          .where('customerUid', isEqualTo: customerUid)
          .where('status', isEqualTo: ReservationStatus.booked.name)
          .where('startAt', isGreaterThan: Timestamp.fromDate(now))
          .orderBy('startAt')
          .limit(limit)
          .get();
      return reservationsFromFirestore([
        for (final doc in snapshot.docs) (id: doc.id, data: doc.data()),
      ], onInvalid: _logger.error);
    } on Object catch (error) {
      // 予約の作成ではないので、permission-denied は認証の失効にする（技術的な決定 52）。
      throw mapFirestoreWriteError(error);
    }
  }

  @override
  Future<List<Reservation>> fetchBookedReservationsEndingAfter({
    required String storeId,
    required DateTime after,
    DateTime? before,
  }) async {
    // 保存の一部なので、書き込みと同じく 15 秒で失敗にする（要件 59）。
    // permission-denied は、予約の作成以外と同じく認証の失効にする（技術的な決定 52）。
    // スタッフでなくなった（メンバーのドキュメントを消された）アカウントは、ここで
    // ログイン画面に戻る。ルールを反映する前の本番でも同じになる（PR #51 の本文）。
    final snapshot = await runFirestoreWrite(
      () => _firestore
          .collection('stores/$storeId/reservations')
          // 複合インデックス（status・endAt）を使う（firestore.indexes.json）。
          // 範囲の条件は `endAt` だけにする。予約が占有する時間（startAt〜endAt）が
          // ある時刻より後にかかるかは、`endAt` で決まるため（技術的な決定 47）。
          // もう始まった予約を数えないなどの判定は、domain の関数で行う。
          .where('status', isEqualTo: ReservationStatus.booked.name)
          .where(
            'endAt',
            isGreaterThan: Timestamp.fromDate(after),
            isLessThan: before == null ? null : Timestamp.fromDate(before),
          )
          .orderBy('endAt')
          // キャッシュの一部の予約だけで数えないよう、サーバーから読む。
          // 届かなければ失敗にして、保存しない。
          .get(const GetOptions(source: Source.server)),
    );
    return reservationsFromFirestore([
      for (final doc in snapshot.docs) (id: doc.id, data: doc.data()),
    ], onInvalid: _logger.error);
  }

  @override
  String newReservationId({required String storeId}) =>
      _firestore.collection('stores/$storeId/reservations').doc().id;

  @override
  Future<void> createReservation({
    required String storeId,
    required String reservationId,
    required NewReservation reservation,
  }) async {
    final reservationRef = _firestore.doc(
      'stores/$storeId/reservations/$reservationId',
    );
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
        occupied = false;
        final slots = [
          for (final slotRef in slotRefs) await transaction.get(slotRef),
        ];
        final existing = slots.where((slot) => slot.exists).toList();
        if (existing.isEmpty) {
          transaction.set(reservationRef, reservationToFirestore(reservation));
          for (final (index, slotRef) in slotRefs.indexed) {
            transaction.set(slotRef, {
              'startAt': Timestamp.fromDate(reservation.slotStarts[index]),
              'reservationId': reservationId,
            });
          }
          return;
        }
        // 同じ ID の予約が、前の確定ですでにできている。
        final alreadyCreated =
            existing.length == slots.length &&
            existing.every(
              (slot) => slot.data()?['reservationId'] == reservationId,
            );
        if (alreadyCreated) return;
        occupied = true;
        throw const WriteConflictException();
      }, timeout: firestoreWriteTimeout);
    } on Object catch (error) {
      if (occupied) throw WriteConflictException(error);
      throw mapFirestoreWriteError(error, permissionDeniedIsConflict: true);
    }
  }

  @override
  Future<void> cancelReservation({
    required String storeId,
    required String reservationId,
    required CancelledBy cancelledBy,
  }) async {
    final reservationRef = _firestore.doc(
      'stores/$storeId/reservations/$reservationId',
    );
    // 予約が読めなかったこと（ないか、壊れている）は、この印で伝える。トランザクションの
    // 中で投げた例外は、Web では別の例外に包まれて届くことがあるため。
    var unreadable = false;
    try {
      // ほかの書き込み（runFirestoreWrite）と同じく、Future 全体にも 15 秒の期限を付ける（要件 59）。
      await _firestore
          .runTransaction((transaction) async {
            unreadable = false;
            final snapshot = await transaction.get(reservationRef);
            final target = cancellationTargetOf(snapshot.data());
            if (target == null) {
              unreadable = true;
              throw StateError('予約 $reservationId が読めないので、キャンセルできません');
            }
            // 前のキャンセルが、タイムアウトのあとに成立していた。
            if (target.alreadyCancelled) return;
            final slotsPath =
                'stores/$storeId/staffMembers/${target.staffMemberId}/slots';
            // 書く前に、すべて読む（トランザクションの決まり）。
            final slots = [
              for (final start in target.slotStarts)
                await transaction.get(
                  _firestore.doc('$slotsPath/${slotIdOf(start)}'),
                ),
            ];
            transaction.update(
              reservationRef,
              cancellationToFirestore(cancelledBy),
            );
            // この予約を指す占有の記録だけを消す。ルールも、消す記録がキャンセルする
            // 予約を指していることを確かめる（技術的な決定 51）。
            for (final slot in slots) {
              if (slot.data()?['reservationId'] == reservationId) {
                transaction.delete(slot.reference);
              }
            }
          }, timeout: firestoreWriteTimeout)
          .timeout(firestoreWriteTimeout);
    } on Object catch (error) {
      // 読めない予約は、ほかの失敗と同じく書き込みの失敗として出す（要件 59）。
      if (unreadable) throw WriteNetworkException(error);
      // permission-denied は、予約の作成ではないので認証の失効にする（技術的な決定 52）。
      throw mapFirestoreWriteError(error);
    }
  }
}

/// キャンセルする予約の、トランザクションの中で使う中身。
typedef CancellationTarget = ({
  bool alreadyCancelled,
  String staffMemberId,
  List<DateTime> slotStarts,
});

/// 予約のドキュメントの中身 [data] から、キャンセルに要るものを取り出す。
/// ドキュメントがない、または読めないときは `null`。
CancellationTarget? cancellationTargetOf(Map<String, Object?>? data) {
  if (data case {
    'status': final String status,
    'staffMemberId': final String staffMemberId,
    'startAt': final Timestamp startAt,
    'durationMinutes': final int durationMinutes,
  }) {
    final start = startAt.toDate().toUtc();
    return (
      alreadyCancelled: status == ReservationStatus.cancelled.name,
      staffMemberId: staffMemberId,
      slotStarts: [
        for (var m = 0; m < durationMinutes; m += slotMinutes)
          start.add(Duration(minutes: m)),
      ],
    );
  }
  return null;
}

/// キャンセルで予約に書く項目（技術的な決定 51）。ルールが許すのは、この 3 つの
/// 項目を変えることだけで、`cancelledAt` はサーバーの時刻に限る。
Map<String, Object?> cancellationToFirestore(CancelledBy cancelledBy) => {
  'status': ReservationStatus.cancelled.name,
  'cancelledAt': FieldValue.serverTimestamp(),
  'cancelledBy': cancelledBy.name,
};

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
          cancelledBy: CancelledBy.values.asNameMap()[data['cancelledBy']],
        ),
      );
    } else {
      onInvalid('予約 ${doc.id} が読めないので、外します');
    }
  }
  return result;
}

void _ignore(String message) {}
