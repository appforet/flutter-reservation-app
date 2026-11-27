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

      expect(
        canCustomerCancel(_reservation(), now: now, deadlineHour: 24),
        isTrue,
      );
    });

    test('予約日の 0:00 になると、キャンセルできない', () {
      final now = DateTime.parse('2026-11-13T00:00:00+09:00');

      expect(
        canCustomerCancel(_reservation(), now: now, deadlineHour: 24),
        isFalse,
      );
    });

    test('予約日の 0:00 の 1 ミリ秒前なら、キャンセルできる', () {
      final now = DateTime.parse(
        '2026-11-13T00:00:00+09:00',
      ).subtract(const Duration(milliseconds: 1));

      expect(
        canCustomerCancel(_reservation(), now: now, deadlineHour: 24),
        isTrue,
      );
    });

    test('予約日の当日（開始時刻の前）は、キャンセルできない', () {
      final now = DateTime.parse('2026-11-13T09:00:00+09:00');

      expect(
        canCustomerCancel(_reservation(), now: now, deadlineHour: 24),
        isFalse,
      );
    });

    test('日付は日本時間で決める（UTC では前日の朝の予約）', () {
      // 日本時間 11-13 8:00 は UTC 11-12 23:00。UTC の日付で決めると、
      // 日本時間 11-12 9:00（UTC 11-12 0:00）からキャンセルできなくなる。
      final startAt = DateTime.parse('2026-11-13T08:00:00+09:00');
      final now = DateTime.parse('2026-11-12T12:00:00+09:00');

      expect(
        canCustomerCancel(
          _reservation(startAt: startAt),
          now: now,
          deadlineHour: 24,
        ),
        isTrue,
      );
    });

    test('キャンセル済みの予約は、キャンセルできない', () {
      final now = DateTime.parse('2026-11-10T12:00:00+09:00');

      expect(
        canCustomerCancel(
          _reservation(status: ReservationStatus.cancelled),
          now: now,
          deadlineHour: 24,
        ),
        isFalse,
      );
    });

    test('前日24時の期限は、予約日の日本時間の 0:00', () {
      expect(
        customerCancelDeadlineOf(_startAt, deadlineHour: 24),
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

  group('キャンセル受付期限の設定ごとの期限（#112 要件 12、テスト方針 1）', () {
    // 予約日は 2026-11-13（金）。前日は 11-12（木）。
    for (final hour in [12, 15, 18, 21]) {
      group('前日$hour時', () {
        final deadline = DateTime.parse(
          '2026-11-12T${hour.toString().padLeft(2, '0')}:00:00+09:00',
        );

        test('期限は、予約日の前日の $hour:00（日本時間）', () {
          expect(
            customerCancelDeadlineOf(_startAt, deadlineHour: hour),
            deadline,
          );
        });

        test('1 分前ならキャンセルできる', () {
          expect(
            canCustomerCancel(
              _reservation(),
              now: deadline.subtract(const Duration(minutes: 1)),
              deadlineHour: hour,
            ),
            isTrue,
          );
        });

        test('ちょうどの時刻からはキャンセルできない', () {
          expect(
            canCustomerCancel(
              _reservation(),
              now: deadline,
              deadlineHour: hour,
            ),
            isFalse,
          );
        });

        test('1 分後はキャンセルできない', () {
          expect(
            canCustomerCancel(
              _reservation(),
              now: deadline.add(const Duration(minutes: 1)),
              deadlineHour: hour,
            ),
            isFalse,
          );
        });
      });
    }

    group('前日24時（既定）', () {
      final deadline = DateTime.parse('2026-11-13T00:00:00+09:00');

      test('1 分前ならキャンセルでき、ちょうどと 1 分後はできない', () {
        bool at(DateTime now) =>
            canCustomerCancel(_reservation(), now: now, deadlineHour: 24);

        expect(at(deadline.subtract(const Duration(minutes: 1))), isTrue);
        expect(at(deadline), isFalse);
        expect(at(deadline.add(const Duration(minutes: 1))), isFalse);
      });
    });

    test('月の初めの予約は、前の月の末日が前日になる', () {
      final startAt = DateTime.parse('2026-12-01T10:00:00+09:00');

      expect(
        customerCancelDeadlineOf(startAt, deadlineHour: 18),
        DateTime.parse('2026-11-30T18:00:00+09:00'),
      );
    });

    test('予約日の 0:00 ちょうどに始まる予約も、前日の時刻が期限', () {
      final startAt = DateTime.parse('2026-11-13T00:00:00+09:00');

      expect(
        customerCancelDeadlineOf(startAt, deadlineHour: 12),
        DateTime.parse('2026-11-12T12:00:00+09:00'),
      );
    });
  });

  group('期限の近く（要件 59・63、PR #58 のレビュー）', () {
    test('期限の 1 分前より後なら、期限の近く', () {
      final now = _startAt.subtract(const Duration(seconds: 30));

      expect(isNearCancelDeadline(deadline: _startAt, now: now), isTrue);
    });

    test('期限の 1 分前ちょうどなら、期限の近く', () {
      final now = _startAt.subtract(cancelDeadlineMargin);

      expect(isNearCancelDeadline(deadline: _startAt, now: now), isTrue);
    });

    test('期限の 1 分より前なら、期限の近くではない', () {
      final now = _startAt.subtract(
        cancelDeadlineMargin + const Duration(milliseconds: 1),
      );

      expect(isNearCancelDeadline(deadline: _startAt, now: now), isFalse);
    });

    test('期限を過ぎていれば、期限の近く', () {
      final now = _startAt.add(const Duration(minutes: 5));

      expect(isNearCancelDeadline(deadline: _startAt, now: now), isTrue);
    });
  });

  group('役割ごとの期限', () {
    test('お客さんは設定の時刻（前日の◯時）、スタッフは開始時刻', () {
      expect(
        cancelDeadlineOf(
          _reservation(),
          by: CancelledBy.customer,
          customerDeadlineHour: 18,
        ),
        DateTime.parse('2026-11-12T18:00:00+09:00'),
      );
      expect(
        cancelDeadlineOf(
          _reservation(),
          by: CancelledBy.staff,
          customerDeadlineHour: 18,
        ),
        _startAt,
      );
    });

    test('お客さんは当日にキャンセルできず、スタッフは開始時刻の前ならできる', () {
      final sameDay = DateTime.parse('2026-11-13T09:00:00+09:00');

      expect(
        canCustomerCancel(_reservation(), now: sameDay, deadlineHour: 24),
        isFalse,
      );
      expect(canStaffCancel(_reservation(), now: sameDay), isTrue);
    });
  });
}
