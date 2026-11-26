import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/upcoming_limit.dart';

/// マイページの 2 つの部分（要件 32）。「ご予約中」（[upcoming]）と「予約履歴」（[past]）。
@immutable
class CustomerReservationList {
  const CustomerReservationList._({required this.upcoming, required this.past});

  /// [reservations]（1 人のお客さんの予約）を、[now] の時点で 2 つに分ける。
  ///
  /// 境目は「これからの予約」（[isUpcoming]）で、同時 3 件の上限とスタッフが
  /// キャンセルできる範囲と同じ判定を使う。
  factory CustomerReservationList.split(
    Iterable<Reservation> reservations, {
    required DateTime now,
  }) {
    final upcoming = <Reservation>[];
    final past = <Reservation>[];
    for (final reservation in reservations) {
      (isUpcoming(reservation, now: now) ? upcoming : past).add(reservation);
    }
    upcoming.sort((a, b) => a.startAt.compareTo(b.startAt));
    past.sort((a, b) => b.startAt.compareTo(a.startAt));
    return CustomerReservationList._(upcoming: upcoming, past: past);
  }

  /// これからの予約（日時の近い順）。
  final List<Reservation> upcoming;

  /// 来店済みとキャンセル済み（新しい順）。
  final List<Reservation> past;

  /// 予約が 1 件もないか。
  bool get isEmpty => upcoming.isEmpty && past.isEmpty;

  /// いちばん近い「これからの予約」の開始時刻。この時刻を過ぎると、その予約は
  /// 過去の予約に移るので、画面が分け直す。これからの予約がなければ `null`。
  DateTime? get nextStartAt => upcoming.isEmpty ? null : upcoming.first.startAt;
}
