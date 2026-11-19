import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/upcoming_limit.dart';

final _now = DateTime.utc(2026, 11, 12);

Reservation _reservation({
  required DateTime startAt,
  ReservationStatus status = ReservationStatus.booked,
}) => Reservation(
  id: 'r-${startAt.millisecondsSinceEpoch}-${status.name}',
  menuName: '全身整体',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: startAt,
  status: status,
);

void main() {
  group('同時 3 件の上限（要件 21）', () {
    test('これからの予約がちょうど 3 件あると、上限に達している', () {
      final reservations = [
        for (var day = 1; day <= 3; day++)
          _reservation(startAt: _now.add(Duration(days: day))),
      ];

      expect(hasReachedUpcomingLimit(reservations, now: _now), isTrue);
    });

    test('キャンセル済みの予約は数えない', () {
      final reservations = [
        _reservation(startAt: _now.add(const Duration(days: 1))),
        _reservation(startAt: _now.add(const Duration(days: 2))),
        _reservation(
          startAt: _now.add(const Duration(days: 3)),
          status: ReservationStatus.cancelled,
        ),
      ];

      expect(hasReachedUpcomingLimit(reservations, now: _now), isFalse);
    });

    test('開始時刻を過ぎた予約は数えない（開始時刻ちょうどは過ぎたものとする）', () {
      final reservations = [
        _reservation(startAt: _now.add(const Duration(days: 1))),
        _reservation(startAt: _now.add(const Duration(days: 2))),
        _reservation(startAt: _now),
        _reservation(startAt: _now.subtract(const Duration(days: 1))),
      ];

      expect(hasReachedUpcomingLimit(reservations, now: _now), isFalse);
    });

    test('開始時刻が現在時刻の 1 分後の予約は、これからの予約として数える', () {
      final reservations = [
        _reservation(startAt: _now.add(const Duration(days: 1))),
        _reservation(startAt: _now.add(const Duration(days: 2))),
        _reservation(startAt: _now.add(const Duration(minutes: 1))),
      ];

      expect(hasReachedUpcomingLimit(reservations, now: _now), isTrue);
    });

    test('これからの予約が 2 件なら、上限に達していない', () {
      final reservations = [
        _reservation(startAt: _now.add(const Duration(days: 1))),
        _reservation(startAt: _now.add(const Duration(days: 2))),
      ];

      expect(hasReachedUpcomingLimit(reservations, now: _now), isFalse);
    });
  });
}
