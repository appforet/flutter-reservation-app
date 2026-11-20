import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/reservation/domain/cancellation_deadline.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';

/// 日本時間 2026-11-13（金）10:00 の予約。
final DateTime _startAt = DateTime.parse('2026-11-13T10:00:00+09:00');

Reservation _reservation({
  DateTime? startAt,
  ReservationStatus status = ReservationStatus.booked,
}) => Reservation(
  id: 'r1',
  menuName: '全身整体',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: startAt ?? _startAt,
  status: status,
);

void main() {
  group('お客さんのキャンセルの期限（要件 35）', () {
    test('予約日の前日 23:59 なら、キャンセルできる', () {
      final now = DateTime.parse('2026-11-12T23:59:00+09:00');

      expect(canCustomerCancel(_reservation(), now: now), isTrue);
    });

    test('予約日の 0:00 になると、キャンセルできない', () {
      final now = DateTime.parse('2026-11-13T00:00:00+09:00');

      expect(canCustomerCancel(_reservation(), now: now), isFalse);
    });

    test('予約日の 0:00 の 1 ミリ秒前なら、キャンセルできる', () {
      final now = DateTime.parse(
        '2026-11-13T00:00:00+09:00',
      ).subtract(const Duration(milliseconds: 1));

      expect(canCustomerCancel(_reservation(), now: now), isTrue);
    });

    test('予約日の当日（開始時刻の前）は、キャンセルできない', () {
      final now = DateTime.parse('2026-11-13T09:00:00+09:00');

      expect(canCustomerCancel(_reservation(), now: now), isFalse);
    });

    test('日付は日本時間で決める（UTC では前日の朝の予約）', () {
      // 日本時間 11-13 8:00 は UTC 11-12 23:00。UTC の日付で決めると、
      // 日本時間 11-12 9:00（UTC 11-12 0:00）からキャンセルできなくなる。
      final startAt = DateTime.parse('2026-11-13T08:00:00+09:00');
      final now = DateTime.parse('2026-11-12T12:00:00+09:00');

      expect(
        canCustomerCancel(_reservation(startAt: startAt), now: now),
        isTrue,
      );
    });

    test('キャンセル済みの予約は、キャンセルできない', () {
      final now = DateTime.parse('2026-11-10T12:00:00+09:00');

      expect(
        canCustomerCancel(
          _reservation(status: ReservationStatus.cancelled),
          now: now,
        ),
        isFalse,
      );
    });

    test('期限は、予約日の日本時間の 0:00', () {
      expect(
        customerCancelDeadlineOf(_startAt),
        DateTime.parse('2026-11-13T00:00:00+09:00'),
      );
    });
  });

  group('スタッフのキャンセルの期限（要件 46）', () {
    test('予約日の当日でも、開始時刻の前ならキャンセルできる', () {
      final now = DateTime.parse('2026-11-13T09:59:00+09:00');

      expect(canStaffCancel(_reservation(), now: now), isTrue);
    });

    test('開始時刻の 1 ミリ秒前なら、キャンセルできる', () {
      final now = _startAt.subtract(const Duration(milliseconds: 1));

      expect(canStaffCancel(_reservation(), now: now), isTrue);
    });

    test('開始時刻ちょうどになると、キャンセルできない', () {
      expect(canStaffCancel(_reservation(), now: _startAt), isFalse);
    });

    test('キャンセル済みの予約は、キャンセルできない', () {
      final now = DateTime.parse('2026-11-12T12:00:00+09:00');

      expect(
        canStaffCancel(
          _reservation(status: ReservationStatus.cancelled),
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('期限の近く（要件 59・63、PR #58 のレビュー）', () {
    test('スタッフは、開始時刻の 1 分前より後なら、期限の近く', () {
      final now = _startAt.subtract(const Duration(seconds: 30));

      expect(
        isNearCancelDeadline(_reservation(), by: CancelledBy.staff, now: now),
        isTrue,
      );
    });

    test('スタッフは、開始時刻の 1 分前ちょうどなら、期限の近く', () {
      final now = _startAt.subtract(cancelDeadlineMargin);

      expect(
        isNearCancelDeadline(_reservation(), by: CancelledBy.staff, now: now),
        isTrue,
      );
    });

    test('スタッフは、開始時刻の 1 分より前なら、期限の近くではない', () {
      final now = _startAt.subtract(
        cancelDeadlineMargin + const Duration(milliseconds: 1),
      );

      expect(
        isNearCancelDeadline(_reservation(), by: CancelledBy.staff, now: now),
        isFalse,
      );
    });

    test('期限を過ぎていれば、期限の近く', () {
      final now = _startAt.add(const Duration(minutes: 5));

      expect(
        isNearCancelDeadline(_reservation(), by: CancelledBy.staff, now: now),
        isTrue,
      );
    });

    test('お客さんは、予約日の 0:00 の近くかで決まる（開始時刻ではない）', () {
      final beforeMidnight = DateTime.parse('2026-11-12T23:59:30+09:00');
      final evening = DateTime.parse('2026-11-12T20:00:00+09:00');

      expect(
        isNearCancelDeadline(
          _reservation(),
          by: CancelledBy.customer,
          now: beforeMidnight,
        ),
        isTrue,
      );
      expect(
        isNearCancelDeadline(
          _reservation(),
          by: CancelledBy.customer,
          now: evening,
        ),
        isFalse,
      );
    });
  });

  group('役割ごとのキャンセルの可否', () {
    test('お客さんは予約日の 0:00 まで、スタッフは開始時刻まで', () {
      final sameDay = DateTime.parse('2026-11-13T09:00:00+09:00');

      expect(
        canCancel(_reservation(), by: CancelledBy.customer, now: sameDay),
        isFalse,
      );
      expect(
        canCancel(_reservation(), by: CancelledBy.staff, now: sameDay),
        isTrue,
      );
    });
  });
}
