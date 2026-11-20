import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/data/firestore_reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';

const _menu120 = Menu(
  id: 'long',
  name: 'じっくり全身整体',
  durationMinutes: 120,
  priceYen: 11000,
  isPublished: true,
);

void main() {
  final start = const JstDate(2026, 11, 13).at(const JstTime(10, 0));
  final reservation = NewReservation(
    customerUid: 'customer-1',
    customerName: 'ゲスト-A1B2',
    staffMemberId: 'incho',
    menu: _menu120,
    startAt: start,
  );

  test('占有の記録の ID は、30 分の開始時刻の Unix 時間の秒数（技術的な決定 48）', () {
    // 日本時間 2026-11-12 10:00。
    expect(
      slotIdOf(const JstDate(2026, 11, 12).at(const JstTime(10, 0))),
      '1794445200',
    );
  });

  test('所要時間を 30 分ずつに分けた数だけ占有する（120 分なら 4 件）', () {
    expect(reservation.slotStarts, [
      start,
      start.add(const Duration(minutes: 30)),
      start.add(const Duration(minutes: 60)),
      start.add(const Duration(minutes: 90)),
    ]);
    expect(reservation.endAt, start.add(const Duration(minutes: 120)));
  });

  test('予約には、予約した時点のメニューとお客さんのお名前を写し、予約済みで作る', () {
    final data = reservationToFirestore(reservation);

    expect(data, {
      'customerUid': 'customer-1',
      'customerName': 'ゲスト-A1B2',
      'staffMemberId': 'incho',
      'menuId': 'long',
      'menuName': 'じっくり全身整体',
      'durationMinutes': 120,
      'priceYen': 11000,
      'startAt': Timestamp.fromDate(start),
      'endAt': Timestamp.fromDate(start.add(const Duration(minutes: 120))),
      'status': 'booked',
      'createdAt': FieldValue.serverTimestamp(),
    });
  });

  test('予約のドキュメントを読み、読めないものは外す', () {
    final invalid = <String>[];
    final reservations = reservationsFromFirestore([
      (
        id: 'r1',
        data: {
          'menuName': '全身整体',
          'durationMinutes': 60,
          'priceYen': 6000,
          'startAt': Timestamp.fromDate(start),
          'status': 'cancelled',
        },
      ),
      (id: 'broken', data: {'status': 'booked'}),
      (
        id: 'unknown-status',
        data: {
          'menuName': '全身整体',
          'durationMinutes': 60,
          'priceYen': 6000,
          'startAt': Timestamp.fromDate(start),
          'status': 'pending',
        },
      ),
    ], onInvalid: invalid.add);

    expect(reservations, [
      Reservation(
        id: 'r1',
        menuName: '全身整体',
        durationMinutes: 60,
        priceYen: 6000,
        startAt: start,
        status: ReservationStatus.cancelled,
      ),
    ]);
    expect(reservations.single.startAt.isUtc, isTrue);
    expect(invalid, hasLength(2));
  });

  test('キャンセル済みの予約は、誰がキャンセルしたかを読む', () {
    final reservations = reservationsFromFirestore([
      for (final (id, by) in [
        ('by-customer', 'customer'),
        ('by-staff', 'staff'),
        ('unknown', 'someone'),
      ])
        (
          id: id,
          data: {
            'menuName': '全身整体',
            'durationMinutes': 60,
            'priceYen': 6000,
            'startAt': Timestamp.fromDate(start),
            'status': 'cancelled',
            'cancelledBy': by,
          },
        ),
    ]);

    expect(
      [for (final r in reservations) r.cancelledBy],
      [
        CancelledBy.customer,
        CancelledBy.staff,
        null,
      ],
    );
  });

  test('予約に写したお客さんのお名前を読む（ないときは空）', () {
    final reservations = reservationsFromFirestore([
      (
        id: 'named',
        data: {
          'customerName': '山田 花子',
          'menuName': '全身整体',
          'durationMinutes': 60,
          'priceYen': 6000,
          'startAt': Timestamp.fromDate(start),
          'status': 'booked',
        },
      ),
      (
        id: 'unnamed',
        data: {
          'menuName': '全身整体',
          'durationMinutes': 60,
          'priceYen': 6000,
          'startAt': Timestamp.fromDate(start),
          'status': 'booked',
        },
      ),
    ]);

    expect([for (final r in reservations) r.customerName], ['山田 花子', '']);
  });

  test('キャンセルでは、状態・キャンセルした日時（サーバーの時刻）・誰がキャンセルしたかだけを書く', () {
    expect(cancellationToFirestore(CancelledBy.customer), {
      'status': 'cancelled',
      'cancelledAt': FieldValue.serverTimestamp(),
      'cancelledBy': 'customer',
    });
    expect(cancellationToFirestore(CancelledBy.staff)['cancelledBy'], 'staff');
  });

  group('キャンセルする予約の読み取り', () {
    Map<String, Object?> data({String status = 'booked', String? by}) => {
      'status': status,
      'cancelledBy': ?by,
      'staffMemberId': 'incho',
      'startAt': Timestamp.fromDate(start),
      'durationMinutes': 120,
    };

    test('担当者と、所要時間ぶんの占有の記録の時刻を取り出す', () {
      final target = cancellationTargetOf(data())!;

      expect(target.status, ReservationStatus.booked);
      expect(target.cancelledBy, isNull);
      expect(target.staffMemberId, 'incho');
      expect(target.slotStarts, reservation.slotStarts);
    });

    test('キャンセル済みの予約は、誰がキャンセルしたかも取り出す', () {
      final target = cancellationTargetOf(
        data(status: 'cancelled', by: 'staff'),
      )!;

      expect(target.status, ReservationStatus.cancelled);
      expect(target.cancelledBy, CancelledBy.staff);
    });

    test('ドキュメントがない、または読めないときは null', () {
      expect(cancellationTargetOf(null), isNull);
      expect(cancellationTargetOf({'status': 'booked'}), isNull);
      expect(cancellationTargetOf(data(status: 'pending')), isNull);
    });
  });
}
