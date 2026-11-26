import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_counts.dart';

import '../../../support/fixed_clock.dart';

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

  group('todayBookedReservationCount（#87 要件 29）', () {
    test('日本時間の今日に開始する予約だけを数える', () {
      // 今は日本時間 2026-11-20（金）0:30（UTC では前の日の 15:30）。
      final clock = FixedClock(DateTime.parse('2026-11-20T00:30:00+09:00'));
      expect(
        todayBookedReservationCount(
          now: clock.now(),
          reservations: [
            _reservation('yesterday-last', '2026-11-19T23:59:00+09:00'),
            _reservation('today-first', '2026-11-20T00:00:00+09:00'),
            _reservation('today-evening', '2026-11-20T18:00:00+09:00'),
            _reservation('tomorrow-first', '2026-11-21T00:00:00+09:00'),
          ],
        ),
        2,
      );
    });

    test('開始時刻を過ぎた予約（来店済み）は数え、キャンセル済みは数えない', () {
      final clock = FixedClock(DateTime.parse('2026-11-20T14:00:00+09:00'));
      expect(
        todayBookedReservationCount(
          now: clock.now(),
          reservations: [
            _reservation('visited', '2026-11-20T10:00:00+09:00'),
            _reservation('upcoming', '2026-11-20T15:00:00+09:00'),
            _reservation(
              'cancelled',
              '2026-11-20T16:00:00+09:00',
              status: ReservationStatus.cancelled,
            ),
          ],
        ),
        2,
      );
    });
  });

  group('thisWeekBookedReservationCount（#87 要件 29、L13）', () {
    // 今は日本時間 2026-11-20（金）。その週は 11-16（月）0:00〜11-23（月）0:00。
    final clock = FixedClock(DateTime.parse('2026-11-20T14:00:00+09:00'));

    test('今日を含む週の月曜 0:00 から次の月曜 0:00 より前までに開始する予約を数える', () {
      expect(
        thisWeekBookedReservationCount(
          now: clock.now(),
          reservations: [
            _reservation('last-sunday', '2026-11-15T23:59:00+09:00'),
            _reservation('monday-first', '2026-11-16T00:00:00+09:00'),
            _reservation('today', '2026-11-20T10:00:00+09:00'),
            _reservation('sunday-last', '2026-11-22T23:59:00+09:00'),
            _reservation('next-monday', '2026-11-23T00:00:00+09:00'),
          ],
        ),
        3,
      );
    });

    test('来店済みは数え、キャンセル済みは数えない', () {
      expect(
        thisWeekBookedReservationCount(
          now: clock.now(),
          reservations: [
            _reservation('visited', '2026-11-17T10:00:00+09:00'),
            _reservation('upcoming', '2026-11-21T10:00:00+09:00'),
            _reservation(
              'cancelled',
              '2026-11-21T11:00:00+09:00',
              status: ReservationStatus.cancelled,
            ),
          ],
        ),
        2,
      );
    });

    test('今日が日曜 23:59 なら、その日までの週を数え、月曜 0:00 なら次の週を数える', () {
      final reservations = [
        _reservation('this-week', '2026-11-18T10:00:00+09:00'),
        _reservation('next-week', '2026-11-24T10:00:00+09:00'),
      ];
      int countAt(String now) => thisWeekBookedReservationCount(
        now: FixedClock(DateTime.parse(now)).now(),
        reservations: reservations,
      );
      expect(countAt('2026-11-22T23:59:00+09:00'), 1);
      expect(countAt('2026-11-23T00:00:00+09:00'), 1);
      expect(
        thisWeekBookedReservationCount(
          now: FixedClock(DateTime.parse('2026-11-23T00:00:00+09:00')).now(),
          reservations: [reservations.first],
        ),
        0,
      );
    });
  });
}
