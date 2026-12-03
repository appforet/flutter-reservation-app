import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
import 'package:reservation_app/features/reservation/domain/staff_member.dart';

/// 担当者の購読を、テストから流したり止めたりできる偽物。
class _StaffStreamRepository implements AvailabilityRepository {
  final staff = StreamController<StaffMember?>();

  @override
  Stream<StaffMember?> watchAssignedStaffMember({required String storeId}) =>
      staff.stream;

  @override
  Stream<List<OccupiedSlot>> watchOccupiedSlots({
    required String storeId,
    required String staffMemberId,
    required DateTime from,
    required DateTime to,
  }) => Stream.value(const []);
}

const _today = JstDate(2026, 11, 27);

void main() {
  late _StaffStreamRepository repository;
  late ProviderContainer container;

  setUp(() {
    repository = _StaffStreamRepository();
    container = ProviderContainer(
      overrides: [availabilityRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    addTearDown(repository.staff.close);
  });

  // 画面を離れて購読が終わると、待っていた担当者のプロバイダーも捨てられる。
  // そのとき捕まえられていないエラーが出ないこと（#127。CI の E2E テストが落ちた）。
  // 捕まえられていないエラーが出ると、テストのフレームワークがこのテストを落とす。
  final period = BookingPeriod.at(
    _today.at(const JstTime(9, 0)),
    daysAhead: 30,
    sameDayCutoffHours: null,
  );
  for (final (name, provider, futureOf) in [
    (
      'occupiedSlotsOn',
      occupiedSlotsOnProvider(_today),
      (ProviderContainer c) => c.read(occupiedSlotsOnProvider(_today).future),
    ),
    (
      'occupiedSlots',
      occupiedSlotsProvider(period.range),
      (ProviderContainer c) =>
          c.read(occupiedSlotsProvider(period.range).future),
    ),
  ]) {
    test('$name: 担当者を待っている間に購読をやめても、捕まえられていないエラーにならない', () async {
      final subscription = container.listen(provider, (_, _) {});
      await Future<void>.delayed(Duration.zero);

      subscription.close();
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });

    test('$name: 担当者を読めないときは、今のとおり読み込みの失敗になる', () async {
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);

      repository.staff.addError(Exception('読めない'));

      await expectLater(
        futureOf(container),
        throwsA(isA<Exception>()),
      );
    });
  }
}
