import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_counts.dart';

Reservation _reservation(
  String id,
  String startAt, {
  ReservationStatus status = ReservationStatus.booked,
}) => Reservation(
  id: id,
  menuName: '全身整体コース',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: DateTime.parse(startAt),
  status: status,
  customerName: '山田 花子',
);

void main() {
  group('bookedReservationCount（#87 要件 29）', () {
    test('予約済みの予約は、開始時刻を過ぎたもの（来店済み）も数える', () {
      expect(
        bookedReservationCount([
          _reservation('past', '2026-11-19T10:00:00+09:00'),
          _reservation('future', '2026-11-19T18:00:00+09:00'),
        ]),
        2,
      );
    });

    test('キャンセル済みは数えない', () {
      expect(
        bookedReservationCount([
          _reservation('booked', '2026-11-19T10:00:00+09:00'),
          _reservation(
            'cancelled',
            '2026-11-19T11:00:00+09:00',
            status: ReservationStatus.cancelled,
          ),
        ]),
        1,
      );
    });

    test('予約がなければ 0', () {
      expect(bookedReservationCount(const []), 0);
    });
  });

  group('reservationWeekOf（L13）', () {
    test('その日を含む週の月曜から日曜までの 7 日を返す', () {
      // 2026-11-19 は木曜。
      expect(reservationWeekOf(const JstDate(2026, 11, 19)), [
        for (var day = 16; day <= 22; day++) JstDate(2026, 11, day),
      ]);
    });

    test('月曜はその週の最初の日、日曜は最後の日', () {
      final monday = reservationWeekOf(const JstDate(2026, 11, 23));
      expect(monday.first, const JstDate(2026, 11, 23));
      final sunday = reservationWeekOf(const JstDate(2026, 11, 22));
      expect(sunday.first, const JstDate(2026, 11, 16));
      expect(sunday.last, const JstDate(2026, 11, 22));
    });

    test('月・年をまたぐ週も 7 日続けて返す', () {
      expect(reservationWeekOf(const JstDate(2027, 1, 1)), [
        const JstDate(2026, 12, 28),
        const JstDate(2026, 12, 29),
        const JstDate(2026, 12, 30),
        const JstDate(2026, 12, 31),
        const JstDate(2027, 1, 1),
        const JstDate(2027, 1, 2),
        const JstDate(2027, 1, 3),
      ]);
    });
  });
}
