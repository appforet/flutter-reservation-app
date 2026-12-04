// 管理者のホームの ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、偽物のリポジトリと固定の時計で、表示する値と操作を確かめる。
// 開いたまま時刻が進むときは、固定の時計の時刻を進め、タイマーは fake_async で進める
// （#202 技術的な決定 8）。
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/staff_home/presentation/staff_home_view_model.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_availability_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/fixed_clock.dart';
import '../../../support/recording_logger.dart';

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

/// 日本時間 2026-11-20（金）12:40。その週は 11-16（月、定休日）〜11-22（日）。
final DateTime _now = DateTime.parse('2026-11-20T12:40:00+09:00');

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

/// 本日の 4 件（うち 1 件はキャンセル済み）と、今週・次の週の予約。
///
/// 今（12:40）から見て、10:00 は来店済み、13:00・18:00 は予約確定。
/// 今週の予約済みの予約は、本日の 3 件と 17 日・22 日の 2 件で 5 件。
List<Reservation> _sampleReservations() => [
  _reservation('t-1800', '2026-11-20T18:00:00+09:00'),
  _reservation('t-1000', '2026-11-20T10:00:00+09:00'),
  _reservation('t-1300', '2026-11-20T13:00:00+09:00'),
  _reservation(
    't-cancelled',
    '2026-11-20T17:00:00+09:00',
    status: ReservationStatus.cancelled,
  ),
  _reservation('w-tue', '2026-11-17T10:00:00+09:00'),
  _reservation('w-sat', '2026-11-21T10:00:00+09:00'),
  _reservation('next-mon', '2026-11-23T10:00:00+09:00'),
];

/// 本日の 13:00 と 18:00〜19:00 の占有の記録。
///
/// 12:40 から見た空きの予約枠は、13:00〜18:30 の 12 枠のうち、占有の 3 枠を除いた 9 枠。
List<OccupiedSlot> _sampleSlots() => [
  for (final (id, time) in [
    ('t-1300', '13:00'),
    ('t-1800', '18:00'),
    ('t-1800', '18:30'),
  ])
    OccupiedSlot(
      startAt: DateTime.parse('2026-11-20T$time:00+09:00'),
      reservationId: id,
    ),
];

/// ViewModel を動かす準備。fake_async で動かすときは、`fakeAsync` の中で作る。
class _Subject {
  _Subject({
    FakeReservationRepository? reservations,
    FakeStoreSettingsRepository? storeSettings,
    FakeAvailabilityRepository? availability,
    FakeAuthRepository? auth,
    DateTime? now,
  }) : reservations =
           reservations ??
           FakeReservationRepository(reservations: _sampleReservations()),
       storeSettings = storeSettings ?? FakeStoreSettingsRepository(),
       availability =
           availability ?? FakeAvailabilityRepository(slots: _sampleSlots()),
       auth = auth ?? FakeAuthRepository(signedInUser: _staff),
       clock = FixedClock(now ?? _now) {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(
          auth: this.auth,
          reservations: this.reservations,
          storeSettings: this.storeSettings,
          availability: this.availability,
        ),
        clockProvider.overrideWithValue(clock),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
    // 画面を開く。画面が開いている間と同じく、購読を続ける。
    subscription = container.listen(staffHomeViewModelProvider, (_, _) {});
  }

  final FakeAuthRepository auth;
  final FakeReservationRepository reservations;
  final FakeStoreSettingsRepository storeSettings;
  final FakeAvailabilityRepository availability;
  final FixedClock clock;
  final logger = RecordingLogger();
  late final ProviderContainer container;
  late final ProviderSubscription<StaffHomeUiState> subscription;

  StaffHomeUiState get state => container.read(staffHomeViewModelProvider);

  StaffHomeViewModel get viewModel =>
      container.read(staffHomeViewModelProvider.notifier);

  List<String> get scheduleIds => [
    for (final item in state.schedule.requireValue) item.reservation.id,
  ];

  ReservationDisplayStatus statusOf(String id) => state.schedule.requireValue
      .firstWhere((item) => item.reservation.id == id)
      .status;

  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

void _settle(FakeAsync async) {
  for (var i = 0; i < 10; i++) {
    async.elapse(Duration.zero);
  }
}

void main() {
  _timeTests();
  _logoutTests();

  group('表示する値', () {
    test('届くまでは、件数は出さず、スケジュールは読み込み中', () {
      final subject = _Subject();

      expect(subject.state.today, const JstDate(2026, 11, 20));
      expect(subject.state.todayCount, isNull);
      expect(subject.state.weekCount, isNull);
      expect(subject.state.openSlotCount, isNull);
      expect(subject.state.schedule.isLoading, isTrue);
      expect(subject.state.weekFailed, isFalse);
      expect(subject.state.slotsFailed, isFalse);
    });

    test('本日・今週の予約の件数と、本日の空きの枠数を出す', () async {
      final subject = _Subject();
      await subject.settle();

      expect(subject.state.todayCount, 3);
      expect(subject.state.weekCount, 5);
      expect(subject.state.openSlotCount, 9);
    });

    test('本日のスケジュールは、予約済みの予約を開始時刻の順に、今の時刻での表示と出す', () async {
      final subject = _Subject();
      await subject.settle();

      expect(subject.scheduleIds, ['t-1000', 't-1300', 't-1800']);
      expect(subject.statusOf('t-1000'), ReservationDisplayStatus.visited);
      expect(subject.statusOf('t-1300'), ReservationDisplayStatus.upcoming);
    });

    test('本日の予約がないときは、スケジュールは空で、件数は 0', () async {
      final subject = _Subject(reservations: FakeReservationRepository());
      await subject.settle();

      expect(subject.state.schedule.requireValue, isEmpty);
      expect(subject.state.todayCount, 0);
      expect(subject.state.weekCount, 0);
    });

    test('予約を読み込めないときは、スケジュールの失敗だけにし、件数は出さない', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      final availability = FakeAvailabilityRepository(slots: _sampleSlots());
      availability.occupied.error = Exception('unavailable');
      final subject = _Subject(
        reservations: reservations,
        availability: availability,
      );
      await subject.settle();

      expect(subject.state.schedule.hasError, isTrue);
      expect(subject.state.todayCount, isNull);
      expect(subject.state.weekCount, isNull);
      // 失敗を 2 か所に出さない。
      expect(subject.state.weekFailed, isFalse);
      expect(subject.state.slotsFailed, isFalse);

      reservations.watched.error = null;
      availability.occupied.error = null;
      subject.viewModel.retry();
      await subject.settle();

      expect(subject.state.todayCount, 3);
      expect(subject.state.openSlotCount, 9);
    });

    test('本日のほかの日の予約だけ読めないときは、今週の件数を失敗にし、再試行で読み直す', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..failingDates.add(const JstDate(2026, 11, 17));
      final subject = _Subject(reservations: reservations);
      await subject.settle();

      expect(subject.state.todayCount, 3);
      expect(subject.state.weekCount, isNull);
      expect(subject.state.weekFailed, isTrue);
      expect(subject.state.slotsFailed, isFalse);

      reservations.failingDates.clear();
      subject.viewModel.retry();
      await subject.settle();

      expect(subject.state.weekCount, 5);
      expect(subject.state.weekFailed, isFalse);
    });

    test('予約の決まりの設定を読めないときは、既定の値で数えず、空きの枠数を失敗にする（#112 要件 20）', () async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.bookingRules.error = Exception('unavailable');
      final subject = _Subject(storeSettings: storeSettings);
      await subject.settle();

      expect(subject.state.openSlotCount, isNull);
      expect(subject.state.slotsFailed, isTrue);
      expect(subject.state.todayCount, 3);

      storeSettings.bookingRules.error = null;
      subject.viewModel.retry();
      await subject.settle();

      expect(subject.state.openSlotCount, 9);
      expect(subject.state.slotsFailed, isFalse);
    });

    test('予約枠の間隔が 60 分なら、1 時間おきの予約枠で数える（#112 要件 18）', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(
          rules: BookingRules.defaults.copyWith(slotIntervalMinutes: 60),
        ),
      );
      await subject.settle();

      // 13:00〜18:00 の 6 枠のうち、13:00・18:00 は埋まっている。
      expect(subject.state.openSlotCount, 4);
    });
  });
}

/// 開いたまま時刻が進むときの表示（#202 テストの方針 1）。
void _timeTests() {
  group('開いたまま時刻が進む', () {
    test('予約の開始時刻を過ぎると、来店済みにし、空きの枠数も減らす', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);
        expect(subject.statusOf('t-1300'), ReservationDisplayStatus.upcoming);
        expect(subject.state.openSlotCount, 9);

        // 13:00 の予約の開始時刻の 1 秒前は、まだ予約確定。
        subject.clock.current = DateTime.parse('2026-11-20T12:59:59+09:00');
        async
          ..elapse(const Duration(minutes: 20) - const Duration(seconds: 1))
          ..elapse(Duration.zero);
        expect(subject.statusOf('t-1300'), ReservationDisplayStatus.upcoming);

        subject.clock.current = DateTime.parse('2026-11-20T13:00:00+09:00');
        async
          ..elapse(const Duration(seconds: 1))
          ..elapse(Duration.zero);
        expect(subject.statusOf('t-1300'), ReservationDisplayStatus.visited);
        // 13:00 の予約枠は占有されていたので、空きの枠数は 9 のまま。
        expect(subject.state.openSlotCount, 9);

        // 13:30 の空きの予約枠を過ぎると、1 つ減る。
        subject.clock.current = DateTime.parse('2026-11-20T13:30:00+09:00');
        async
          ..elapse(const Duration(minutes: 30))
          ..elapse(Duration.zero);
        expect(subject.state.openSlotCount, 8);
      });
    });

    test('当日予約の締切を過ぎた予約枠は、数えなくなる', () {
      fakeAsync((async) {
        // 開始3時間前なら、12:40 には 15:40 より後の空きの枠だけを数える。
        final subject = _Subject(
          storeSettings: FakeStoreSettingsRepository(
            rules: BookingRules.defaults.copyWith(sameDayCutoffHours: 3),
          ),
        );
        _settle(async);
        final before = subject.state.openSlotCount!;

        // 16:00 の締切（13:00）を過ぎる。
        subject.clock.current = DateTime.parse('2026-11-20T13:00:00+09:00');
        async
          ..elapse(const Duration(minutes: 20))
          ..elapse(Duration.zero);

        expect(subject.state.openSlotCount, before - 1);
      });
    });

    test('日が変わると、本日の日付と件数を次の日で求め直す', () {
      fakeAsync((async) {
        final subject = _Subject(
          now: DateTime.parse('2026-11-20T23:00:00+09:00'),
        );
        _settle(async);
        expect(subject.state.today, const JstDate(2026, 11, 20));
        expect(subject.state.todayCount, 3);

        subject.clock.current = DateTime.parse('2026-11-21T00:00:00+09:00');
        async.elapse(const Duration(hours: 1));
        _settle(async);

        expect(subject.state.today, const JstDate(2026, 11, 21));
        expect(subject.state.todayCount, 1);
        expect(subject.scheduleIds, ['w-sat']);
        // 同じ週なので、今週の件数は変わらない。
        expect(subject.state.weekCount, 5);
      });
    });

    test('日曜から月曜に変わると、今週の件数を次の週の 7 日で求め直す', () {
      fakeAsync((async) {
        final subject = _Subject(
          now: DateTime.parse('2026-11-22T23:00:00+09:00'),
        );
        _settle(async);
        expect(subject.state.weekCount, 5);

        subject.clock.current = DateTime.parse('2026-11-23T00:00:00+09:00');
        async.elapse(const Duration(hours: 1));
        _settle(async);

        expect(subject.state.today, const JstDate(2026, 11, 23));
        // 次の週（11-23〜11-29）の予約済みの予約は、next-mon の 1 件だけ。
        expect(subject.state.weekCount, 1);
        expect(subject.scheduleIds, ['next-mon']);
        expect(
          subject.reservations.watchedDates,
          contains(const JstDate(2026, 11, 29)),
        );
      });
    });

    test('refresh で、いまの時刻で求め直す（アプリが前面に戻ったとき）', () async {
      final subject = _Subject();
      await subject.settle();

      subject.clock.current = DateTime.parse('2026-11-20T13:10:00+09:00');
      subject.viewModel.refresh();

      expect(subject.statusOf('t-1300'), ReservationDisplayStatus.visited);
    });

    test('破棄したら、タイマーを残さない', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);
        expect(
          async.pendingTimers.where((t) => t.duration > Duration.zero),
          isNotEmpty,
        );

        subject.container.dispose();

        expect(
          async.pendingTimers.where((t) => t.duration > Duration.zero),
          isEmpty,
        );
      });
    });
  });
}

/// ログアウトの操作（#202 要件 9）。確認のダイアログは画面が出す。
void _logoutTests() {
  group('ログアウト', () {
    test('メールアドレスでログインしているスタッフは、匿名ではない', () async {
      final subject = _Subject();
      await subject.settle();

      expect(subject.viewModel.isAnonymousOrUnknown, isFalse);
    });

    test('ログアウトすると、サービスでログアウトして true を返す', () async {
      final subject = _Subject();
      await subject.settle();

      expect(await subject.viewModel.logout(), isTrue);
      expect(subject.auth.calls, contains('signOut'));
    });

    test('ログアウトに失敗したら、記録して false を返し、処理中を戻す', () async {
      final subject = _Subject();
      await subject.settle();
      subject.auth.signOutError = const AuthNetworkException();

      expect(await subject.viewModel.logout(), isFalse);
      expect(subject.logger.errors, ['ログアウトできませんでした']);
      expect(subject.state.loggingOut, isFalse);
    });

    test('処理中に二度呼んでも、ログアウトは 1 回で、二度目は null を返す', () async {
      final subject = _Subject();
      await subject.settle();
      final gate = Completer<void>();
      subject.auth.signOutGate = gate;

      final first = subject.viewModel.logout();
      expect(subject.state.loggingOut, isTrue);
      final second = await subject.viewModel.logout();
      gate.complete();

      expect(second, isNull);
      expect(await first, isTrue);
      expect(subject.state.loggingOut, isFalse);
      expect(
        subject.auth.calls.where((call) => call == 'signOut'),
        hasLength(1),
      );
    });

    test('画面を閉じたあとも、ログアウトできる', () async {
      final subject = _Subject();
      await subject.settle();
      final viewModel = subject.viewModel;
      subject.subscription.close();
      await subject.settle();

      expect(await viewModel.logout(), isTrue);
      expect(subject.auth.calls, contains('signOut'));
    });
  });
}
