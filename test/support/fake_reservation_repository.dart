import 'dart:async';

import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_day_range.dart';

import 'fake_value_stream.dart';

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

  /// 予約を作ったときに呼ぶ（占有の記録を流し直すなど）。引数は予約の ID と内容。
  void Function(String reservationId, NewReservation reservation)? onCreated;

  /// [watchCustomerReservations] で流す値の元。`hold` と `error` で、読み込み中と
  /// 失敗を再現する。予約を作る・キャンセルすると、[reservations] を流し直す。
  ///
  /// 偽物なので、お客さんで絞り込まない（[reservations] はすべて、ログイン中の
  /// お客さんの予約として扱う）。
  late final watched = FakeValueStream<List<Reservation>>([...reservations]);

  /// [watchCustomerReservations] に渡されたお客さんの ID（呼ばれた順）。
  final watchedCustomerUids = <String>[];

  /// [cancelReservation] に渡された引数（呼ばれた順。失敗したものも含む）。
  final cancelCalls = <({String reservationId, CancelledBy cancelledBy})>[];

  /// 次の [cancelReservation] で投げるエラー。
  WriteException? nextCancelError;

  /// [cancelReservation] を止めておくための仕掛け。完了させるまで終わらない。
  Completer<void>? cancelGate;

  /// 予約をキャンセルしたときに呼ぶ（占有の記録を消すなど）。引数は予約の ID。
  void Function(String reservationId)? onCancelled;

  var _nextId = 1;

  @override
  Stream<List<Reservation>> watchCustomerReservations({
    required String storeId,
    required String customerUid,
  }) {
    watchedCustomerUids.add(customerUid);
    return watched.stream();
  }

  /// [watchReservationsOn] に渡された日付（呼ばれた順）。
  final watchedDates = <JstDate>[];

  /// [watchReservationsOn] で、値の代わりにエラーを流す日付（その日の読み込みだけが
  /// 失敗するときの再現）。次からの購読に効く。
  final failingDates = <JstDate>{};

  /// [watchReservationsOn] も [watched] から流す（`hold`・`error` も同じく効く）。
  /// [reservations] のうち、開始時刻が [date] の日の範囲（本物のクエリと同じ
  /// [ReservationDayRange]）に入るものを、開始時刻の早い順に流す。
  @override
  Stream<List<Reservation>> watchReservationsOn({
    required String storeId,
    required JstDate date,
  }) {
    watchedDates.add(date);
    if (failingDates.contains(date)) {
      return Stream.error(Exception('unavailable'));
    }
    final range = ReservationDayRange.of(date);
    return watched.stream().map(
      (all) => [
        for (final reservation in all)
          if (range.contains(reservation.startAt)) reservation,
      ]..sort((a, b) => a.startAt.compareTo(b.startAt)),
    );
  }

  /// [reservations] の今の中身を、購読している全員に流し直す。
  void publish() => watched.emit([...reservations]);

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
        customerName: reservation.customerName,
      ),
    );
    publish();
    onCreated?.call(reservationId, reservation);
  }

  @override
  Future<void> cancelReservation({
    required String storeId,
    required String reservationId,
    required CancelledBy cancelledBy,
  }) async {
    cancelCalls.add((reservationId: reservationId, cancelledBy: cancelledBy));
    await cancelGate?.future;
    final error = nextCancelError;
    if (error != null) {
      nextCancelError = null;
      throw error;
    }
    final index = reservations.indexWhere((r) => r.id == reservationId);
    // 本物と同じく、ない予約は失敗にする。
    if (index < 0) {
      throw WriteNetworkException(StateError('予約 $reservationId がありません'));
    }
    final current = reservations[index];
    if (current.status == ReservationStatus.cancelled) {
      // 同じ役割でキャンセル済みなら、何も書かずに成功とする。別の役割でキャンセル済み
      // なら失敗にする（本物と同じ）。
      if (current.cancelledBy == cancelledBy) return;
      throw WriteNetworkException(StateError('予約 $reservationId はキャンセル済みです'));
    }
    reservations[index] = reservations[index].copyWith(
      status: ReservationStatus.cancelled,
      cancelledBy: cancelledBy,
    );
    publish();
    onCancelled?.call(reservationId);
  }
}
