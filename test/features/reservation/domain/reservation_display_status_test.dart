import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';

import '../../../support/fixed_clock.dart';

/// 日本時間 2026-11-12（木）14:00。
final _clock = FixedClock(DateTime.parse('2026-11-12T14:00:00+09:00'));

Reservation _reservation({
  required DateTime startAt,
  ReservationStatus status = ReservationStatus.booked,
}) => Reservation(
  id: 'r1',
  menuName: '全身整体',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: startAt,
  status: status,
);

void main() {
  group('予約の画面での表示（要件 21・22、L7・L14）', () {
    test('予約済みで、開始時刻が今より前なら「来店済み」', () {
      final reservation = _reservation(
        startAt: _clock.now().subtract(const Duration(minutes: 1)),
      );

      expect(
        reservationDisplayStatusOf(reservation, now: _clock.now()),
        ReservationDisplayStatus.visited,
      );
    });

    test('予約済みで、開始時刻が今ちょうどなら「来店済み」（これからの予約ではない）', () {
      final reservation = _reservation(startAt: _clock.now());

      expect(
        reservationDisplayStatusOf(reservation, now: _clock.now()),
        ReservationDisplayStatus.visited,
      );
    });

    test('予約済みで、開始時刻が今より後なら「予約確定」（これからの予約）', () {
      final reservation = _reservation(
        startAt: _clock.now().add(const Duration(minutes: 1)),
      );

      expect(
        reservationDisplayStatusOf(reservation, now: _clock.now()),
        ReservationDisplayStatus.upcoming,
      );
    });

    for (final (relation, offset) in [
      ('より前', const Duration(minutes: -1)),
      ('と同じ', Duration.zero),
      ('より後', const Duration(minutes: 1)),
    ]) {
      test('キャンセル済みは、開始時刻が今$relationでも「キャンセル」', () {
        final reservation = _reservation(
          startAt: _clock.now().add(offset),
          status: ReservationStatus.cancelled,
        );

        expect(
          reservationDisplayStatusOf(reservation, now: _clock.now()),
          ReservationDisplayStatus.cancelled,
        );
      });
    }

    test('時計が進むと、同じ予約が「予約確定」から「来店済み」に替わる（データは予約済みのまま）', () {
      final clock = FixedClock(DateTime.parse('2026-11-12T13:59:00+09:00'));
      final reservation = _reservation(
        startAt: DateTime.parse('2026-11-12T14:00:00+09:00'),
      );
      expect(
        reservationDisplayStatusOf(reservation, now: clock.now()),
        ReservationDisplayStatus.upcoming,
      );

      clock.current = DateTime.parse('2026-11-12T14:00:00+09:00');

      expect(
        reservationDisplayStatusOf(reservation, now: clock.now()),
        ReservationDisplayStatus.visited,
      );
      expect(reservation.status, ReservationStatus.booked);
    });
  });
}
