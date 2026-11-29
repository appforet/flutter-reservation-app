import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
import 'package:reservation_app/features/reservation/domain/staff_member.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'availability_repository.g.dart';

/// 空き枠の計算に使う、担当者と占有の記録の読み込み（Firestore）。
class AvailabilityRepository {
  AvailabilityRepository({
    required FirebaseFirestore firestore,
    required AppLogger logger,
  }) : _firestore = firestore,
       _logger = logger;

  final FirebaseFirestore _firestore;
  final AppLogger _logger;

  /// 予約を受け付ける担当者（MVP の 1 人）を購読する。`isActive` の担当者が
  /// いなければ `null`。お客さんは担当者を選ばない（要件 15）。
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

  /// [staffMemberId] の担当者の、開始時刻が [from] 以上 [to] 未満の占有の記録を購読する。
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

/// 担当者と占有の記録のリポジトリ。テストでは偽物に差し替える。
///
/// Firebase の初期化とエミュレータへの接続は、先に `startFirebase`
/// （`lib/app_container.dart`）が行う。
@Riverpod(keepAlive: true)
AvailabilityRepository availabilityRepository(Ref ref) =>
    AvailabilityRepository(
      firestore: FirebaseFirestore.instance,
      logger: ref.watch(appLoggerProvider),
    );

/// 予約を受け付ける担当者（MVP の 1 人）。
@Riverpod(retry: noRetry)
Stream<StaffMember?> assignedStaffMember(Ref ref) => ref
    .watch(availabilityRepositoryProvider)
    .watchAssignedStaffMember(storeId: ref.watch(storeIdProvider));

/// 担当者の、予約できる期間の日付の範囲 [range]（`BookingPeriod.range`）の占有の記録。
///
/// 期間そのもの（求めた時刻を含む）ではなく日付の範囲で購読するので、開いたまま
/// 期間を求め直しても、同じ日の範囲ならつなぎ直さない。
@Riverpod(retry: noRetry)
Stream<List<OccupiedSlot>> occupiedSlots(Ref ref, BookingDateRange range) =>
    _watchAssignedStaffSlots(
      ref,
      from: range.first.at(const JstTime(0, 0)),
      to: range.last.addDays(1).at(const JstTime(0, 0)),
    );

/// 担当者の、日本時間の [date] の 0:00 から翌日の 0:00 までの占有の記録。
///
/// 予約できる期間（[occupiedSlots]）は、当日予約を受け付けないときは翌日からなので、
/// 管理者のホームの本日の空きの枠数（#87 要件 28）は、今日の分だけをこれで読む。読み方は [occupiedSlots] と同じ。
@Riverpod(retry: noRetry)
Stream<List<OccupiedSlot>> occupiedSlotsOn(Ref ref, JstDate date) =>
    _watchAssignedStaffSlots(
      ref,
      from: date.at(const JstTime(0, 0)),
      to: date.addDays(1).at(const JstTime(0, 0)),
    );

/// 担当者を待ってから、その担当者の [from] から [to] までの占有の記録を流す。
/// 担当者がいなければ空の一覧を 1 回だけ流す。
///
/// 担当者を待っている間に呼び出し元の購読が終わる（画面を離れた）と、担当者の
/// プロバイダーも捨てられ、`.future` は値を出さないまま StateError で終わる（#127）。
/// 呼び出し元が捨てられたあとは誰も結果を受け取らないので、エラーは記録だけ残して捨て、
/// 何も流さずに終わる。呼び出し元がまだ使われているときのエラーは、今のとおり投げ直す
/// （読み込みの失敗になる）。`avoid_catching_errors` に合わせ、エラーの種類ではなく
/// `ref.mounted` で分ける。
Stream<List<OccupiedSlot>> _watchAssignedStaffSlots(
  Ref ref, {
  required DateTime from,
  required DateTime to,
}) async* {
  final repository = ref.watch(availabilityRepositoryProvider);
  final storeId = ref.watch(storeIdProvider);
  // 捨てられたあとは ref を読めないので、記録の出し先は先に取り出しておく。
  final logger = ref.watch(appLoggerProvider);
  final StaffMember? staff;
  try {
    staff = await ref.watch(assignedStaffMemberProvider.future);
  } on Object catch (error) {
    if (ref.mounted) rethrow;
    logger.info('担当者の読み込み中に購読が終わったので、結果を捨てました（$error）');
    return;
  }
  // 担当者が届いたのと同時に捨てられていたら、何も流さない。
  if (!ref.mounted) return;
  if (staff == null) {
    yield const [];
    return;
  }
  yield* repository.watchOccupiedSlots(
    storeId: storeId,
    staffMemberId: staff.id,
    from: from,
    to: to,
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
