import 'dart:async';

import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_repository.dart';

/// 手書きの偽物の予約のリポジトリ。作った予約をメモリに持つ。
class FakeReservationRepository implements ReservationRepository {
  FakeReservationRepository({List<Reservation> reservations = const []})
    : reservations = [...reservations];

  /// お客さんの予約（[fetchCustomerReservations] で返すもの）。
  final List<Reservation> reservations;

  /// [createReservation] で作った予約。
  final created = <NewReservation>[];

  /// [createReservation] が呼ばれた回数（失敗したものも含む）。
  int createCalls = 0;

  /// [fetchCustomerReservations] が呼ばれた回数。
  int fetchCalls = 0;

  /// 次の [createReservation] で投げるエラー。
  WriteException? nextCreateError;

  /// 次の [fetchCustomerReservations] で投げるエラー。
  WriteException? nextFetchError;

  /// [createReservation] を止めておくための仕掛け。完了させるまで終わらない。
  Completer<void>? createGate;

  /// 予約を作ったときに呼ぶ（占有の記録を流し直すなど）。
  void Function(NewReservation reservation)? onCreated;

  @override
  Future<List<Reservation>> fetchCustomerReservations({
    required String storeId,
    required String customerUid,
  }) async {
    fetchCalls++;
    final error = nextFetchError;
    if (error != null) {
      nextFetchError = null;
      throw error;
    }
    return [...reservations];
  }

  @override
  Future<String> createReservation({
    required String storeId,
    required NewReservation reservation,
  }) async {
    createCalls++;
    await createGate?.future;
    final error = nextCreateError;
    if (error != null) {
      nextCreateError = null;
      throw error;
    }
    created.add(reservation);
    final id = 'created-${created.length}';
    reservations.add(
      Reservation(
        id: id,
        menuName: reservation.menu.name,
        durationMinutes: reservation.menu.durationMinutes,
        priceYen: reservation.menu.priceYen,
        startAt: reservation.startAt,
        status: ReservationStatus.booked,
      ),
    );
    onCreated?.call(reservation);
    return id;
  }
}
