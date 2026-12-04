import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/reservation/application/reservation_service.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_rejection.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_availability_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fake_profile_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/fixed_clock.dart';
import '../../../support/recording_logger.dart';

// 予約の確定とキャンセルの手順（技術的な決定 25・26）。
// 今は、日本時間 2026-11-12（木）9:00。

const _customer = AuthUser(
  uid: 'c1',
  isAnonymous: true,
  displayName: 'ゲスト-A1B2',
);

const _profile = CustomerProfile(
  memberNumber: 1,
  fields: ProfileFields(lastName: '山田', firstName: '花子'),
);

const _nov13 = JstDate(2026, 11, 13); // 金曜（明日）
const _ten = JstTime(10, 0);
final Menu _menu = seedMenus.first;

Reservation _booked(String id, DateTime startAt) => Reservation(
  id: id,
  menuName: '全身整体',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: startAt,
  status: ReservationStatus.booked,
);

/// メニューの読み込みで、WriteException でない失敗を投げる偽物。
class _BrokenMenuRepository extends FakeMenuRepository {
  @override
  Future<Menu?> fetchMenu({required String storeId, required String menuId}) =>
      Future.error(StateError('読み込めない'));
}

void main() {
  late FakeAuthRepository auth;
  late FakeMenuRepository menus;
  late FakeAvailabilityRepository availability;
  late FakeReservationRepository reservations;
  late FakeStoreSettingsRepository storeSettings;
  late FakeProfileRepository profiles;
  late FixedClock clock;
  late RecordingLogger logger;

  ProviderContainer newContainer() => ProviderContainer.test(
    overrides: [
      ...fakeRepositoryOverrides(
        auth: auth,
        menus: menus,
        availability: availability,
        reservations: reservations,
        storeSettings: storeSettings,
        profiles: profiles,
      ),
      clockProvider.overrideWithValue(clock),
      appLoggerProvider.overrideWithValue(logger),
    ],
  );

  // ViewModel と同じく、購読せずに読んで、すぐ呼ぶ。サービスのプロバイダーは
  // keepAlive なので、書き込みの間に破棄されることはない。
  ReservationService service() =>
      newContainer().read(reservationServiceProvider);

  setUp(() {
    auth = FakeAuthRepository(signedInUser: _customer);
    menus = FakeMenuRepository();
    availability = FakeAvailabilityRepository();
    reservations = FakeReservationRepository();
    storeSettings = FakeStoreSettingsRepository();
    profiles = FakeProfileRepository(profiles: {'c1': _profile});
    clock = FixedClock(defaultTestNow);
    logger = RecordingLogger();
  });

  group('予約の確定', () {
    Future<void> confirm({
      String reservationId = 'r1',
      Menu? menu,
      DateTime? startAt,
    }) => service().confirmReservation(
      reservationId: reservationId,
      menu: menu ?? _menu,
      startAt: startAt ?? _nov13.at(_ten),
    );

    test('予約の ID は、予約のリポジトリで決める', () {
      expect(service().newReservationId(), 'new-1');
      expect(reservations.createCalls, 0);
    });

    test('選んだメニューとお客さんのお名前を写し、担当者に、渡した ID で予約する', () async {
      await confirm();

      expect(reservations.createdIds, ['r1']);
      final created = reservations.created['r1']!;
      expect(created.customerUid, 'c1');
      // お名前は表示名（ゲスト-A1B2）ではなく、プロフィールの姓と名（#134 要件 4）。
      expect(created.customerName, '山田　花子');
      expect(created.staffMemberId, seedStaffMember.id);
      expect(created.menu, _menu);
      expect(created.startAt, _nov13.at(_ten));
    });

    test('プロフィールのドキュメントがなくなっていたら、空のお名前で書かずに、書き込みの失敗にする', () async {
      profiles.deleteProfile('c1');

      await expectLater(confirm(), throwsA(isA<WriteNetworkException>()));
      expect(reservations.createCalls, 0);
    });

    group('予約の決まりの設定で確かめる（#112 要件 11・20）', () {
      // 今は 2026-11-12（木）9:00。
      const today = JstDate(2026, 11, 12);

      void useRules(BookingRules rules) =>
          storeSettings = FakeStoreSettingsRepository(rules: rules);

      test('当日予約を受け付けるとき（開始3時間前）、締切より後の今日の予約枠は予約できる', () async {
        useRules(BookingRules.defaults.copyWith(sameDayCutoffHours: 3));

        await confirm(startAt: today.at(const JstTime(12, 30)));

        expect(reservations.createdIds, ['r1']);
      });

      test('締切ちょうど（開始が今の 3 時間後）の今日の予約枠は、予約できる期間の外として断る', () async {
        useRules(BookingRules.defaults.copyWith(sameDayCutoffHours: 3));

        await expectLater(
          confirm(startAt: today.at(const JstTime(12, 0))),
          throwsA(isA<OutsideBookingPeriodRejection>()),
        );
        expect(reservations.createCalls, 0);
      });

      test('日時選択を開いたまま締切を過ぎた予約枠も、確定のときに断る', () async {
        useRules(BookingRules.defaults.copyWith(sameDayCutoffHours: 3));
        // 9:00 には予約できた 12:30 の予約枠を、9:31 に確定する。
        clock.current = today.at(const JstTime(9, 31));

        await expectLater(
          confirm(startAt: today.at(const JstTime(12, 30))),
          throwsA(isA<OutsideBookingPeriodRejection>()),
        );
        expect(reservations.createCalls, 0);
      });

      test('送り直しで、前の確定が成立していれば、そのあと締切を過ぎていても成功にする（PR #130 のレビュー）', () async {
        useRules(BookingRules.defaults.copyWith(sameDayCutoffHours: 3));
        final startAt = today.at(const JstTime(12, 30));
        // 9:29 の確定は成立したが、応答が届かず失敗に見えた。
        clock.current = today.at(const JstTime(9, 29));
        await confirm(startAt: startAt);
        // 9:31（12:30 の締切 9:30 を過ぎた）に、同じ予約 ID で送り直す。
        clock.current = today.at(const JstTime(9, 31));

        await confirm(startAt: startAt);

        expect(reservations.created.keys, ['r1']);
        expect(
          reservations.reservations.where((r) => r.id == 'r1'),
          hasLength(1),
        );
      });

      test('期間の外で、同じ予約 ID の予約がまだなければ、送り直しでも断る', () async {
        useRules(BookingRules.defaults.copyWith(sameDayCutoffHours: 3));
        clock.current = today.at(const JstTime(9, 31));

        await expectLater(
          confirm(startAt: today.at(const JstTime(12, 30))),
          throwsA(isA<OutsideBookingPeriodRejection>()),
        );
        expect(reservations.createCalls, 0);
      });

      test('予約を受け付ける期間（2週間先まで）の最後の日は予約でき、その翌日は断る', () async {
        useRules(BookingRules.defaults.copyWith(bookingDaysAhead: 14));

        await confirm(startAt: const JstDate(2026, 11, 26).at(_ten));
        expect(reservations.createdIds, ['r1']);

        await expectLater(
          confirm(
            reservationId: 'r2',
            startAt: const JstDate(2026, 11, 27).at(_ten),
          ),
          throwsA(isA<OutsideBookingPeriodRejection>()),
        );
      });

      test('当日の予約も、同時に持てる予約の上限（3 件）に数える', () async {
        useRules(BookingRules.defaults.copyWith(sameDayCutoffHours: 1));
        // 今日の予約 1 件と、明日以降の 2 件で 3 件。
        reservations = FakeReservationRepository(
          reservations: [
            _booked('today', today.at(const JstTime(15, 0))),
            _booked('b14', const JstDate(2026, 11, 14).at(_ten)),
            _booked('b15', const JstDate(2026, 11, 15).at(_ten)),
          ],
        );

        await expectLater(confirm(), throwsA(isA<UpcomingLimitRejection>()));
        expect(reservations.createCalls, 0);
      });

      test('今日の予約を含めて 2 件なら、今日の予約枠をもう 1 件予約できる', () async {
        useRules(BookingRules.defaults.copyWith(sameDayCutoffHours: 1));
        reservations = FakeReservationRepository(
          reservations: [
            _booked('today', today.at(const JstTime(15, 0))),
            _booked('b14', const JstDate(2026, 11, 14).at(_ten)),
          ],
        );

        await confirm(startAt: today.at(const JstTime(16, 0)));

        expect(reservations.createdIds, ['r1']);
      });

      test('設定を読めないときは、既定の値で確かめず、通信の失敗にして予約を作らない', () async {
        storeSettings.bookingRules.error =
            const BookingRulesUnavailableException();

        await expectLater(confirm(), throwsA(isA<WriteNetworkException>()));
        expect(reservations.createCalls, 0);
      });
    });

    test('予約できる期間の外（今日）なら、予約を作らない', () async {
      await expectLater(
        confirm(startAt: JstDate.fromInstant(defaultTestNow).at(_ten)),
        throwsA(isA<OutsideBookingPeriodRejection>()),
      );
      expect(reservations.createCalls, 0);
    });

    test('ログインしていなければ、認証の失効として、予約の決まりの設定も読まずに、予約を作らない', () async {
      auth = FakeAuthRepository();
      // 本物では、ログインしていないと設定の読み込みも拒否される。先に読むと、
      // 認証の失効ではなく通信の失敗になってしまう（PR #125 の確かめ）。
      storeSettings.bookingRules.error =
          const BookingRulesUnavailableException();

      await expectLater(
        confirm(),
        throwsA(isA<WriteSessionExpiredException>()),
      );
      expect(storeSettings.bookingRulesFetchCount, 0);
      expect(reservations.createCalls, 0);
    });

    test('選んだあとにメニューの料金が変わったら、予約を作らない', () async {
      menus.fetchOverrides[_menu.id] = _menu.copyWith(priceYen: 7000);

      await expectLater(confirm(), throwsA(isA<MenuChangedRejection>()));
      expect(reservations.createCalls, 0);
    });

    test('選んだあとにメニューが非公開になったら、予約を作らない', () async {
      menus.fetchOverrides[_menu.id] = _menu.copyWith(isPublished: false);

      await expectLater(confirm(), throwsA(isA<MenuChangedRejection>()));
      expect(reservations.createCalls, 0);
    });

    test('選んだあとにメニューが削除されたら、予約を作らない（#99）', () async {
      menus.fetchOverrides[_menu.id] = null;

      await expectLater(confirm(), throwsA(isA<MenuChangedRejection>()));
      expect(reservations.createCalls, 0);
    });

    test('これからの予約が 3 件あれば、予約を作らない', () async {
      reservations = FakeReservationRepository(
        reservations: [
          for (var day = 14; day <= 16; day++)
            _booked('b$day', JstDate(2026, 11, day).at(_ten)),
        ],
      );

      await expectLater(confirm(), throwsA(isA<UpcomingLimitRejection>()));
      expect(reservations.createCalls, 0);
    });

    test('送り直しでは、同じ ID の予約（前の確定）を上限に数えない', () async {
      reservations = FakeReservationRepository(
        reservations: [
          _booked('b14', const JstDate(2026, 11, 14).at(_ten)),
          _booked('b15', const JstDate(2026, 11, 15).at(_ten)),
          _booked('r1', _nov13.at(_ten)),
        ],
      );

      await confirm();

      expect(reservations.createdIds, ['r1']);
    });

    test('予約を受け付ける担当者がいなければ、枠の競合として、予約を作らない', () async {
      availability = FakeAvailabilityRepository(staffMember: null);

      await expectLater(confirm(), throwsA(isA<WriteConflictException>()));
      expect(reservations.createCalls, 0);
    });

    test('書き込みの失敗は、そのまま投げる', () async {
      reservations.nextCreateError = const WriteConflictException();

      await expectLater(confirm(), throwsA(isA<WriteConflictException>()));
    });

    test('リポジトリの外の失敗は、通信の失敗にして、予約を作らない', () async {
      menus = _BrokenMenuRepository();

      await expectLater(confirm(), throwsA(isA<WriteNetworkException>()));
      expect(reservations.createCalls, 0);
    });
  });

  group('キャンセル', () {
    // 明日 10:00 の予約。お客さんの期限は明日の 0:00、スタッフの期限は明日の 10:00。
    final tomorrow = _booked('b1', _nov13.at(_ten));

    setUp(() {
      reservations = FakeReservationRepository(reservations: [tomorrow]);
    });

    for (final (by, deadline) in [
      (CancelledBy.customer, _nov13.at(const JstTime(0, 0))),
      (CancelledBy.staff, _nov13.at(_ten)),
    ]) {
      group(by.name, () {
        test('期限の直前なら、その役割でキャンセルする', () async {
          clock.current = deadline.subtract(const Duration(minutes: 1));

          expect(await service().cancelReservation(tomorrow, by: by), isTrue);
          expect(reservations.cancelCalls, [
            (reservationId: 'b1', cancelledBy: by),
          ]);
          expect(reservations.reservations.single.cancelledBy, by);
        });

        test('期限ちょうどなら、何も書かずに false を返す', () async {
          clock.current = deadline;

          expect(await service().cancelReservation(tomorrow, by: by), isFalse);
          expect(reservations.cancelCalls, isEmpty);
        });

        test('期限の近くでルールに拒否されたら、通信の失敗にして、記録する', () async {
          clock.current = deadline.subtract(const Duration(seconds: 30));
          reservations.nextCancelError = const WriteSessionExpiredException();

          await expectLater(
            service().cancelReservation(tomorrow, by: by),
            throwsA(isA<WriteNetworkException>()),
          );
          expect(logger.errors, [
            '予約 b1 を ${by.name} としてキャンセルできませんでした',
          ]);
        });

        test('期限から遠いところでの認証の失効は、そのまま投げる', () async {
          clock.current = deadline.subtract(const Duration(hours: 1));
          reservations.nextCancelError = const WriteSessionExpiredException();

          await expectLater(
            service().cancelReservation(tomorrow, by: by),
            throwsA(isA<WriteSessionExpiredException>()),
          );
        });
      });
    }

    group('キャンセル受付期限の設定（#112 要件 12〜14）', () {
      // 前日18時: 期限は 11-12 18:00。
      final deadline = DateTime.parse('2026-11-12T18:00:00+09:00');

      setUp(() {
        storeSettings = FakeStoreSettingsRepository(
          rules: BookingRules.defaults.copyWith(customerCancelDeadlineHour: 18),
        );
      });

      test('お客さんは、設定の時刻の 1 分前ならキャンセルする', () async {
        clock.current = deadline.subtract(const Duration(minutes: 1));

        expect(
          await service().cancelReservation(tomorrow, by: CancelledBy.customer),
          isTrue,
        );
        expect(storeSettings.bookingRulesFetchCount, 1);
      });

      test('お客さんは、設定の時刻ちょうどなら、何も書かずに false を返す', () async {
        clock.current = deadline;

        expect(
          await service().cancelReservation(tomorrow, by: CancelledBy.customer),
          isFalse,
        );
        expect(reservations.cancelCalls, isEmpty);
      });

      test('キャンセルしようとした時点の設定で決める（画面を開いたあとに変わった設定）', () async {
        clock.current = deadline.subtract(const Duration(minutes: 1));
        // 画面を開いたときは前日24時だったが、キャンセルの前に前日12時に変わった。
        storeSettings.bookingRules.emit(
          BookingRules.defaults.copyWith(customerCancelDeadlineHour: 12),
        );

        expect(
          await service().cancelReservation(tomorrow, by: CancelledBy.customer),
          isFalse,
        );
        expect(reservations.cancelCalls, isEmpty);
      });

      for (final (name, error) in [
        ('キャッシュにもない', const BookingRulesUnavailableException()),
        (
          'Firestore の失敗・時間切れ',
          BookingRulesUnavailableException(TimeoutException('読み込み')),
        ),
      ]) {
        test('設定を読めなければ（$name）、既定の値では動かず、通信の失敗にして記録する', () async {
          clock.current = deadline.subtract(const Duration(hours: 1));
          storeSettings.bookingRules.error = error;

          await expectLater(
            service().cancelReservation(tomorrow, by: CancelledBy.customer),
            throwsA(isA<WriteNetworkException>()),
          );
          expect(reservations.cancelCalls, isEmpty);
          expect(logger.errors, hasLength(1));
        });
      }

      test(
        '設定の読み込みで、通信と関係のない失敗（プログラムの誤り）は、通信の失敗に変えずに投げ直し、記録する（PR #129 のレビュー）',
        () async {
          clock.current = deadline.subtract(const Duration(hours: 1));
          storeSettings.bookingRules.error = StateError('誤り');

          await expectLater(
            service().cancelReservation(tomorrow, by: CancelledBy.customer),
            throwsA(isA<StateError>()),
          );
          expect(reservations.cancelCalls, isEmpty);
          expect(logger.errors, hasLength(1));
        },
      );

      test('予約済みでない予約は、設定を読まずに false を返す（PR #129 のレビュー）', () async {
        clock.current = deadline.subtract(const Duration(hours: 1));
        // 読めば失敗する状態でも、読まないので通信の失敗にならない。
        storeSettings.bookingRules.error = TimeoutException('読み込み');

        expect(
          await service().cancelReservation(
            tomorrow.copyWith(
              status: ReservationStatus.cancelled,
              cancelledBy: CancelledBy.staff,
            ),
            by: CancelledBy.customer,
          ),
          isFalse,
        );
        expect(storeSettings.bookingRulesFetchCount, 0);
        expect(reservations.cancelCalls, isEmpty);
      });

      test('スタッフのキャンセルは、設定を読まない（期限は開始時刻のまま）', () async {
        clock.current = deadline.add(const Duration(hours: 1));

        expect(
          await service().cancelReservation(tomorrow, by: CancelledBy.staff),
          isTrue,
        );
        expect(storeSettings.bookingRulesFetchCount, 0);
      });

      test('書き込みの間に期限が早まって拒否されたら、新しい設定で期限の近くかを決める', () async {
        // 前日18時で 30 分前に始めたキャンセルが届く前に、前日12時に変わって拒否された。
        clock.current = deadline.subtract(const Duration(minutes: 30));
        final gate = reservations.cancelGate = Completer<void>();
        final cancelling = service().cancelReservation(
          tomorrow,
          by: CancelledBy.customer,
        );
        await pumpEventQueue();
        storeSettings.bookingRules.emit(
          BookingRules.defaults.copyWith(customerCancelDeadlineHour: 12),
        );
        reservations.nextCancelError = const WriteSessionExpiredException();
        gate.complete();

        await expectLater(cancelling, throwsA(isA<WriteNetworkException>()));
      });
    });

    test('別の役割がキャンセル済みなら、失敗にする', () async {
      reservations = FakeReservationRepository(
        reservations: [
          tomorrow.copyWith(
            status: ReservationStatus.cancelled,
            cancelledBy: CancelledBy.customer,
          ),
        ],
      );

      // キャンセル済みの予約は、画面に「キャンセル」が出ない。届いた予約が古いときの
      // 書き込みを再現するため、予約済みのままの予約を渡す。
      await expectLater(
        service().cancelReservation(tomorrow, by: CancelledBy.staff),
        throwsA(isA<WriteNetworkException>()),
      );
      expect(logger.errors, hasLength(1));
    });
  });
}
