import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/reservation/domain/customer_reservation_list.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';

/// 日本時間 2026-11-12（木）14:00。
final DateTime _now = DateTime.parse('2026-11-12T14:00:00+09:00');

Reservation _reservation(
  String id,
  String startAt, {
  ReservationStatus status = ReservationStatus.booked,
}) => Reservation(
  id: id,
  menuName: '全身整体',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: DateTime.parse(startAt),
  status: status,
);

List<String> _ids(List<Reservation> reservations) => [
  for (final reservation in reservations) reservation.id,
];

void main() {
  group('お客さんの予約一覧の分け方（要件 32）', () {
    test('これからの予約は日時の近い順、過去の予約・キャンセル済みは新しい順に並ぶ', () {
      final list = CustomerReservationList.split([
        _reservation('later', '2026-11-20T15:00:00+09:00'),
        _reservation('past-old', '2026-11-03T16:00:00+09:00'),
        _reservation('sooner', '2026-11-13T10:00:00+09:00'),
        _reservation('past-new', '2026-11-10T11:00:00+09:00'),
      ], now: _now);

      expect(_ids(list.upcoming), ['sooner', 'later']);
      expect(_ids(list.past), ['past-new', 'past-old']);
    });

    test('開始時刻を過ぎた予約済みの予約は、過去の予約に入る', () {
      final list = CustomerReservationList.split([
        _reservation('started', '2026-11-12T13:30:00+09:00'),
        _reservation('now', '2026-11-12T14:00:00+09:00'),
        _reservation('next', '2026-11-12T14:30:00+09:00'),
      ], now: _now);

      expect(_ids(list.upcoming), ['next']);
      expect(_ids(list.past), ['now', 'started']);
    });

    test('キャンセル済みの予約は、開始時刻がこれからでも過去の予約・キャンセル済みに入る', () {
      final list = CustomerReservationList.split([
        _reservation(
          'cancelled',
          '2026-11-20T15:00:00+09:00',
          status: ReservationStatus.cancelled,
        ),
        _reservation('past', '2026-11-10T11:00:00+09:00'),
      ], now: _now);

      expect(list.upcoming, isEmpty);
      expect(_ids(list.past), ['cancelled', 'past']);
    });

    test('予約が 1 件もなければ空', () {
      final list = CustomerReservationList.split(const [], now: _now);

      expect(list.isEmpty, isTrue);
      expect(
        CustomerReservationList.split([
          _reservation('past', '2026-11-10T11:00:00+09:00'),
        ], now: _now).isEmpty,
        isFalse,
      );
    });

    test('次に分け直す時刻は、いちばん近い「これからの予約」の開始時刻', () {
      final list = CustomerReservationList.split([
        _reservation('later', '2026-11-20T15:00:00+09:00'),
        _reservation('sooner', '2026-11-13T10:00:00+09:00'),
      ], now: _now);

      expect(list.nextStartAt, DateTime.parse('2026-11-13T10:00:00+09:00'));
      expect(
        CustomerReservationList.split(const [], now: _now).nextStartAt,
        isNull,
      );
    });
  });
}
