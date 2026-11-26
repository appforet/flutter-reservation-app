import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_day_range.dart';
import 'package:reservation_app/features/reservation/domain/slot_minutes.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reservation_repository.g.dart';

/// 予約の読み書き（Firestore）。
///
/// 失敗は `WriteException` の各クラスで投げる（技術的な決定 52）。
class ReservationRepository {
  ReservationRepository({
    required FirebaseFirestore firestore,
    required AppLogger logger,
  }) : _firestore = firestore,
       _logger = logger;

  final FirebaseFirestore _firestore;
  final AppLogger _logger;

  /// [customerUid] のお客さんの予約を、キャンセル済み・過去のものも含めてすべて購読する
  /// （お客さんの予約一覧、要件 32）。並び順は決めない（画面の側で分ける）。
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

  /// 開始時刻が [date]（日本時間）の日の予約を、担当者・お客さんをまたいで、
  /// キャンセル済みのものも含めて購読する（スタッフの予約一覧、要件 44・45）。
  /// 開始時刻の早い順に並べて流す。
  Stream<List<Reservation>> watchReservationsOn({
    required String storeId,
    required JstDate date,
  }) {
    final range = ReservationDayRange.of(date);
    return _firestore
        .collection('stores/$storeId/reservations')
        // 範囲の条件と並べ替えが同じ 1 つの項目（startAt）なので、複合インデックスは
        // 要らない。担当者をまたいで 1 回のクエリで読む（技術的な決定 47）。
        // ルールは、その店舗のスタッフにだけ、このクエリを許す。
        // 始まりは含み、終わりは含まない（ReservationDayRange.contains と同じ）。
        .where(
          'startAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(range.start),
          isLessThan: Timestamp.fromDate(range.end),
        )
        .orderBy('startAt')
        .snapshots()
        .map(
          (snapshot) => reservationsFromFirestore([
            for (final doc in snapshot.docs) (id: doc.id, data: doc.data()),
          ], onInvalid: _logger.error),
        );
  }

  /// [customerUid] のお客さんの「これからの予約」（予約済みで、開始時刻が [now] より後）を、
  /// 開始時刻の早い順に [limit] 件まで読む。
  ///
  /// 予約の確定の前に、同時 3 件の上限（要件 21）を確かめるために使う。
  /// 確定の一部なので、失敗は書き込みの失敗と同じく `WriteException` で投げる。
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

  /// 店舗の予約済みの予約のうち、終了時刻が [after] より後（[before] があれば、
  /// [before] より前）のもの（担当者をまたいで）を、サーバーから読む。
  ///
  /// スタッフが営業時間・休業日を保存する前に、変更にかかる予約を数えるために使う
  /// （要件 53）。保存の一部なので、失敗は書き込みの失敗と同じく `WriteException` で投げる。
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

  /// 新しい予約の ID を決める（`doc().id`、技術的な決定 56）。通信はしない。
  String newReservationId({required String storeId}) =>
      _firestore.collection('stores/$storeId/reservations').doc().id;

  /// 予約本体と、所要時間ぶんの占有の記録を、1 回のトランザクションで書く
  /// （技術的な決定 4・56）。ID は [newReservationId] で決めたものを渡す。
  ///
  /// 占有の記録がすでにあれば、何も書かずに `WriteConflictException` を投げる。
  /// ただし、占有の記録がすべて [reservationId] を指しているときは、同じ予約が
  /// すでにできている（前の確定がタイムアウトのあとに成立していた）ので、
  /// 何も書かずに成功とする。同じ ID で送り直しても、予約は 2 件にならない。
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
        // 互いに関係しないので、同時に読む。
        final slots = await Future.wait([
          for (final slotRef in slotRefs) transaction.get(slotRef),
        ]);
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

  /// [reservationId] の予約をキャンセルする（技術的な決定 4・51）。
  ///
  /// 1 回のトランザクションで、予約の `status` を `cancelled` にし、`cancelledAt`
  /// （サーバーの時刻）と `cancelledBy`（[cancelledBy]）を書き、この予約を指す占有の
  /// 記録を削除する。15 秒で完了しなければ `WriteNetworkException` を投げる。
  ///
  /// すでに [cancelledBy] と同じ役割でキャンセル済みなら、何も書かずに成功とする
  /// （前のキャンセルがタイムアウトのあとに成立していた場合）。別の役割でキャンセル済み
  /// のときと、予約がない・読めないときは、何も書かずに `WriteNetworkException` を投げる。
  /// お客さんのキャンセルとスタッフのキャンセルの両方で使う。いつまでキャンセルできるかは、
  /// 呼び出す側が確かめる。
  Future<void> cancelReservation({
    required String storeId,
    required String reservationId,
    required CancelledBy cancelledBy,
  }) {
    final reservationRef = _firestore.doc(
      'stores/$storeId/reservations/$reservationId',
    );
    // 15 秒で失敗にし、失敗をドメインのエラーに変える（要件 59、技術的な決定 52）。
    // permission-denied は、予約の作成ではないので認証の失効になる。
    return runFirestoreWrite(
      () => _firestore.runTransaction<void>((transaction) async {
        final snapshot = await transaction.get(reservationRef);
        final target = cancellationTargetOf(snapshot.data());
        // 予約がない、または読めない。ほかの失敗と同じく、書き込みの失敗として出す。
        if (target == null) {
          throw WriteNetworkException(
            StateError('予約 $reservationId が読めないので、キャンセルできません'),
          );
        }
        if (target.status == ReservationStatus.cancelled) {
          // 同じ役割の前のキャンセルが、タイムアウトのあとに成立していた。
          if (target.cancelledBy == cancelledBy) return;
          // 確認の間に、別の役割の人（お客さんとスタッフ）がキャンセルしていた。
          // こちらのキャンセルは成立していないので、成功にはしない（その他の失敗）。
          // 一覧は購読しているので、相手のキャンセル済みの印が出る。
          throw WriteNetworkException(
            StateError(
              '予約 $reservationId は、すでに ${target.cancelledBy?.name} がキャンセルしています',
            ),
          );
        }
        final slotsPath =
            'stores/$storeId/staffMembers/${target.staffMemberId}/slots';
        // 書く前に、すべて読む（トランザクションの決まり）。互いに関係しないので、同時に読む。
        final slots = await Future.wait([
          for (final start in target.slotStarts)
            transaction.get(_firestore.doc('$slotsPath/${slotIdOf(start)}')),
        ]);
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
      }, timeout: firestoreWriteTimeout),
    );
  }
}

/// 予約のリポジトリ。テストでは偽物に差し替える。
///
/// Firebase の初期化とエミュレータへの接続は、先に `startFirebase`
/// （`lib/app_container.dart`）が行う。
@Riverpod(keepAlive: true)
ReservationRepository reservationRepository(Ref ref) => ReservationRepository(
  firestore: FirebaseFirestore.instance,
  logger: ref.watch(appLoggerProvider),
);

/// [customerUid] のお客さんの予約（キャンセル済み・過去のものも含む。要件 32・37）。
///
/// 並べ替えと「これからの予約」との分け方は、画面が現在時刻で行う
/// （`CustomerReservationList`）。
@Riverpod(retry: noRetry)
Stream<List<Reservation>> customerReservations(Ref ref, String customerUid) =>
    ref
        .watch(reservationRepositoryProvider)
        .watchCustomerReservations(
          storeId: ref.watch(storeIdProvider),
          customerUid: customerUid,
        );

/// 開始時刻が [date] の日の予約（キャンセル済みも含む）。開始時刻の早い順
/// （スタッフの予約一覧、要件 44・45）。
@Riverpod(retry: noRetry)
Stream<List<Reservation>> staffReservationsOn(Ref ref, JstDate date) => ref
    .watch(reservationRepositoryProvider)
    .watchReservationsOn(storeId: ref.watch(storeIdProvider), date: date);

/// キャンセルする予約の、トランザクションの中で使う中身。
typedef CancellationTarget = ({
  ReservationStatus status,

  /// 誰がキャンセルしたか。キャンセル済みの予約だけが持つ。
  CancelledBy? cancelledBy,
  String staffMemberId,
  List<DateTime> slotStarts,
});

/// 予約のドキュメントの中身 [data] から、キャンセルに要るものを取り出す。
/// ドキュメントがない、または読めないときは `null`。
CancellationTarget? cancellationTargetOf(Map<String, Object?>? data) {
  final status = ReservationStatus.values.asNameMap()[data?['status']];
  if (data case {
    'staffMemberId': final String staffMemberId,
    'startAt': final Timestamp startAt,
    'durationMinutes': final int durationMinutes,
  } when status != null) {
    final start = startAt.toDate().toUtc();
    return (
      status: status,
      cancelledBy: CancelledBy.values.asNameMap()[data['cancelledBy']],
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
          customerName: switch (data['customerName']) {
            final String name => name,
            _ => '',
          },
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
