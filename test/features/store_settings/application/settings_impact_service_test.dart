import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/store_settings/application/settings_impact_service.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/schedule_changes.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/fixed_clock.dart';
import '../../../support/recording_logger.dart';

// 店舗設定の変更にかかる予約の数え上げ（要件 52・53）。
// 今は、日本時間 2026-11-12（木）9:00。

const _nov13 = JstDate(2026, 11, 13); // 金曜
const _nov14 = JstDate(2026, 11, 14); // 土曜

Reservation _booked(String id, JstDate date, JstTime start) => Reservation(
  id: id,
  menuName: '全身整体',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: date.at(start),
  status: ReservationStatus.booked,
);

void main() {
  late FakeStoreSettingsRepository storeSettings;
  late FakeReservationRepository reservations;
  late RecordingLogger logger;
  late ProviderContainer container;

  // ViewModel と同じく、購読せずに読んで、すぐ呼ぶ（プロバイダーが破棄された
  // あとに Ref を使っていれば、失敗する）。
  SettingsImpactService service() =>
      container.read(settingsImpactServiceProvider);

  setUp(() {
    storeSettings = FakeStoreSettingsRepository();
    reservations = FakeReservationRepository(
      reservations: [
        _booked('fri-10', _nov13, const JstTime(10, 0)),
        _booked('fri-15', _nov13, const JstTime(15, 0)),
        _booked('sat-10', _nov14, const JstTime(10, 0)),
      ],
    );
    logger = RecordingLogger();
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(
          storeSettings: storeSettings,
          reservations: reservations,
        ),
        clockProvider.overrideWithValue(FixedClock(defaultTestNow)),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
  });

  test('営業時間と休業日の両方にかかる予約は、1 件と数える', () async {
    // 金曜を定休日にし、金曜（11/13）と土曜（11/14）を休業日に足す。金曜の 2 件は
    // 両方にかかるが、1 件ずつと数える。
    final changes = ScheduleChanges(
      days: {DateTime.friday: DayHours.defaultClosed},
      addedClosedDates: {_nov13, _nov14},
    );

    expect(await service().countAffectedBySchedule(changes), 3);
    // 終了時刻が今より後の予約を読む。
    expect(reservations.fetchBookedRanges, [
      (after: defaultTestNow, before: null),
    ]);
  });

  test('営業時間の変更は、変えた曜日だけを保存済みの営業時間に当てて数える', () async {
    // ほかの端末で金曜を定休日にしてあれば、土曜だけを変えたときに、金曜の予約は
    // （変更の前からかかっているので）数えない。
    storeSettings.businessHours.emit(
      seedBusinessHours.withDay(DateTime.friday, DayHours.defaultClosed),
    );

    expect(
      await service().countAffectedBySchedule(
        const ScheduleChanges(
          days: {DateTime.saturday: DayHours.defaultClosed},
        ),
      ),
      1,
    );
  });

  test('すでに休業日の日を足しても、新しくかかる予約はない', () async {
    storeSettings.closed.emit({_nov13});

    expect(
      await service().countAffectedBySchedule(
        ScheduleChanges(addedClosedDates: {_nov13}),
      ),
      0,
    );
  });

  test('外した休業日では数えない', () async {
    // 仕様の説明のためのテスト（壊れても失敗しない）。外した日の予約は、変える前から
    // 休業日にかかっているので、外した日を当てても当てなくても、新しくかかる件数は同じ。
    // 金曜（11/13）を休業日から外し、土曜（11/14）を足す。土曜の 1 件だけを数える。
    storeSettings.closed.emit({_nov13});

    expect(
      await service().countAffectedBySchedule(
        ScheduleChanges(
          addedClosedDates: {_nov14},
          removedClosedDates: {_nov13},
        ),
      ),
      1,
    );
  });

  test('読んでいる間にサービスのプロバイダーが破棄されても、数え終えられる', () async {
    final gate = Completer<void>();
    reservations.fetchBookedGate = gate;

    final count = service().countAffectedBySchedule(
      ScheduleChanges(addedClosedDates: {_nov13}),
    );
    // 購読していないので、次の回でサービスのプロバイダーが破棄される。
    await Future<void>.delayed(Duration.zero);
    gate.complete();

    expect(await count, 2);
  });

  test('予約を読めなかったら、記録して書き込みの失敗を投げる', () async {
    reservations.nextFetchBookedError = const WriteNetworkException();

    await expectLater(
      service().countAffectedBySchedule(
        ScheduleChanges(addedClosedDates: {_nov13}),
      ),
      throwsA(isA<WriteNetworkException>()),
    );
    expect(logger.errors, ['設定の変更にかかる予約を数えられませんでした']);
  });
}
