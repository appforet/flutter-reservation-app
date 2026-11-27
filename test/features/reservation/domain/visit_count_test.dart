import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/visit_count.dart';

import '../../../support/fixed_clock.dart';

/// 日本時間 2026-11-12（木）14:00。
final _clock = FixedClock(DateTime.parse('2026-11-12T14:00:00+09:00'));

Reservation _reservation(
  String id, {
  required DateTime startAt,
  ReservationStatus status = ReservationStatus.booked,
}) => Reservation(
  id: id,
  menuName: '全身整体',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: startAt,
  status: status,
);

void main() {
  group('来店の回数（要件 33）', () {
    test('予約がないときは 0 回', () {
      expect(visitCountOf(const [], now: _clock.now()), 0);
    });

    test('予約済みで、開始時刻が今より前の予約を数える', () {
      final reservations = [
        _reservation(
          'a',
          startAt: _clock.now().subtract(const Duration(days: 7)),
        ),
        _reservation(
          'b',
          startAt: _clock.now().subtract(const Duration(minutes: 1)),
        ),
      ];

      expect(visitCountOf(reservations, now: _clock.now()), 2);
    });

    test('開始時刻が今ちょうどの予約は数える', () {
      final reservations = [_reservation('a', startAt: _clock.now())];

      expect(visitCountOf(reservations, now: _clock.now()), 1);
    });

    test('これからの予約（開始時刻が今より後）は数えない', () {
      final reservations = [
        _reservation(
          'a',
          startAt: _clock.now().add(const Duration(minutes: 1)),
        ),
      ];

      expect(visitCountOf(reservations, now: _clock.now()), 0);
    });

    for (final (relation, offset) in [
      ('より前', const Duration(minutes: -1)),
      ('と同じ', Duration.zero),
      ('より後', const Duration(minutes: 1)),
    ]) {
      test('キャンセル済みは、開始時刻が今$relationでも数えない', () {
        final reservations = [
          _reservation(
            'a',
            startAt: _clock.now().add(offset),
            status: ReservationStatus.cancelled,
          ),
        ];

        expect(visitCountOf(reservations, now: _clock.now()), 0);
      });
    }

    test('来店済み・キャンセル済み・これからの予約が混ざっていても、来店済みだけを数える', () {
      final now = _clock.now();
      final reservations = [
        _reservation(
          'visited',
          startAt: now.subtract(const Duration(hours: 1)),
        ),
        _reservation('just-now', startAt: now),
        _reservation('upcoming', startAt: now.add(const Duration(hours: 1))),
        _reservation(
          'cancelled',
          startAt: now.subtract(const Duration(hours: 2)),
          status: ReservationStatus.cancelled,
        ),
      ];

      expect(visitCountOf(reservations, now: now), 2);
    });
  });
}
