import 'dart:async';

import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_repository.dart';

/// 手書きの偽物の予約のリポジトリ。作った予約をメモリに持つ。
class FakeReservationRepository implements ReservationRepository {
  FakeReservationRepository({List<Reservation> reservations = const []})
    : reservations = [...reservations];

  /// お客さんの予約（キャンセル済み・過去のものも含む）。
  final List<Reservation> reservations;

  /// [createReservation] で作った予約（ID → 内容）。
  final created = <String, NewReservation>{};

  /// [createReservation] が呼ばれた回数（失敗したもの・送り直しも含む）。
  int createCalls = 0;

  /// [createReservation] に渡された予約の ID（呼ばれた順）。
  final createdIds = <String>[];

  /// [fetchUpcomingReservations] が呼ばれた回数。
  int fetchCalls = 0;

  /// 次の [createReservation] で投げるエラー。
  WriteException? nextCreateError;

  /// 次の [fetchUpcomingReservations] で投げるエラー。
  WriteException? nextFetchError;

  /// [fetchBookedReservationsEndingAfter] が呼ばれた回数。
  int get fetchBookedCalls => fetchBookedRanges.length;

  /// [fetchBookedReservationsEndingAfter] に渡された範囲（呼ばれた順）。
  final fetchBookedRanges = <({DateTime after, DateTime? before})>[];

  /// 次の [fetchBookedReservationsEndingAfter] で投げるエラー。
  WriteException? nextFetchBookedError;

  /// [fetchBookedReservationsEndingAfter] を止めておくための仕掛け。完了させるまで終わらない。
  Completer<void>? fetchBookedGate;

  /// 1 回目の [createReservation] を止めておくための仕掛け。完了させるまで終わらない。
  Completer<void>? createGate;

  /// 予約を作ったときに呼ぶ（占有の記録を流し直すなど）。
  void Function(NewReservation reservation)? onCreated;

  var _nextId = 1;

  @override
  Future<List<Reservation>> fetchUpcomingReservations({
    required String storeId,
    required String customerUid,
    required DateTime now,
    required int limit,
  }) async {
    fetchCalls++;
    final error = nextFetchError;
    if (error != null) {
      nextFetchError = null;
      throw error;
    }
    final upcoming = [
      for (final reservation in reservations)
        if (reservation.status == ReservationStatus.booked &&
            reservation.startAt.isAfter(now))
          reservation,
    ]..sort((a, b) => a.startAt.compareTo(b.startAt));
    return upcoming.take(limit).toList();
  }

  @override
  Future<List<Reservation>> fetchBookedReservationsEndingAfter({
    required String storeId,
    required DateTime after,
    DateTime? before,
  }) async {
    fetchBookedRanges.add((after: after, before: before));
    await fetchBookedGate?.future;
    final error = nextFetchBookedError;
    if (error != null) {
      nextFetchBookedError = null;
      throw error;
    }
    return [
      for (final reservation in reservations)
        if (reservation.status == ReservationStatus.booked &&
            reservation.endAt.isAfter(after) &&
            (before == null || reservation.endAt.isBefore(before)))
          reservation,
    ]..sort((a, b) => a.endAt.compareTo(b.endAt));
  }

  @override
  String newReservationId({required String storeId}) => 'new-${_nextId++}';

  @override
  Future<void> createReservation({
    required String storeId,
    required String reservationId,
    required NewReservation reservation,
  }) async {
    createCalls++;
    createdIds.add(reservationId);
    // 止めるのは 1 回目の呼び出しだけ。送り直しは止めない。
    if (createCalls == 1) await createGate?.future;
    final error = nextCreateError;
    if (error != null) {
      nextCreateError = null;
      throw error;
    }
    // 同じ ID の予約がすでにあれば、何も書かずに成功とする（本物と同じ）。
    if (created.containsKey(reservationId)) return;
    created[reservationId] = reservation;
    reservations.add(
      Reservation(
        id: reservationId,
        menuName: reservation.menu.name,
        durationMinutes: reservation.menu.durationMinutes,
        priceYen: reservation.menu.priceYen,
        startAt: reservation.startAt,
        status: ReservationStatus.booked,
      ),
    );
    onCreated?.call(reservation);
  }
}
