// ホームの ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、偽物のリポジトリと固定の時計で、表示する値と操作を確かめる。
// 開いたまま時刻が進むときは、固定の時計の時刻を進め、タイマーは fake_async で進める
// （#202 技術的な決定 8）。
//
// ホームには書き込みの操作がないので、結果の型・二度呼びは確かめない。
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/home/presentation/home_view_model.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fake_profile_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/fixed_clock.dart';

const _customer = AuthUser(
  uid: 'c1',
  isAnonymous: false,
  displayName: '山田 花子',
);

const _customerProfile = CustomerProfile(
  memberNumber: 1,
  fields: ProfileFields(lastName: '山田', firstName: '花子'),
);

/// 日本時間 2026-11-12（木）14:00。
final DateTime _now = DateTime.parse('2026-11-12T14:00:00+09:00');

Reservation _reservation(
  String id,
  String startAt, {
  ReservationStatus status = ReservationStatus.booked,
}) => Reservation(
  id: id,
  menuName: '全身整体',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: DateTime.parse(startAt),
  status: status,
);

List<Reservation> _sampleReservations() => [
  // 今日 18:00 の予約（いちばん近い、これからの予約）。
  _reservation('today', '2026-11-12T18:00:00+09:00'),
  // 明日 10:00 の予約。
  _reservation('tomorrow', '2026-11-13T10:00:00+09:00'),
  // キャンセルした予約（これからの予約には入れない）。
  _reservation(
    'cancelled',
    '2026-11-12T16:00:00+09:00',
    status: ReservationStatus.cancelled,
  ),
];

/// ViewModel を動かす準備。fake_async で動かすときは、`fakeAsync` の中で作る
/// （外で作ると、タイマーが fake_async の時計で進まない）。
class _Subject {
  _Subject({
    FakeReservationRepository? reservations,
    FakeMenuRepository? menus,
    FakeStoreSettingsRepository? storeSettings,
    FakeProfileRepository? profiles,
    DateTime? now,
  }) : reservations =
           reservations ??
           FakeReservationRepository(reservations: _sampleReservations()),
       menus = menus ?? FakeMenuRepository(),
       storeSettings = storeSettings ?? FakeStoreSettingsRepository(),
       profiles =
           profiles ??
           FakeProfileRepository(profiles: {'c1': _customerProfile}),
       clock = FixedClock(now ?? _now) {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(
          auth: auth,
          reservations: this.reservations,
          menus: this.menus,
          storeSettings: this.storeSettings,
          profiles: this.profiles,
        ),
        clockProvider.overrideWithValue(clock),
      ],
    );
    // 画面を開く。画面が開いている間と同じく、購読を続ける（自動で破棄されないように）。
    container.listen(homeViewModelProvider, (_, _) {});
  }

  final auth = FakeAuthRepository(signedInUser: _customer);
  final FakeReservationRepository reservations;
  final FakeMenuRepository menus;
  final FakeStoreSettingsRepository storeSettings;
  final FakeProfileRepository profiles;
  final FixedClock clock;
  late final ProviderContainer container;

  HomeUiState get state => container.read(homeViewModelProvider);

  HomeViewModel get viewModel => container.read(homeViewModelProvider.notifier);

  /// ログイン状態・プロフィール・予約・メニュー・営業時間が届くまで待つ。
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

/// fake_async の中で、ログイン状態・予約などが届くまで進める。
void _settle(FakeAsync async) {
  for (var i = 0; i < 10; i++) {
    async.elapse(Duration.zero);
  }
}

/// 表示を求め直すタイマー（Riverpod が破棄のために仕掛ける 0 秒のタイマーを除く）。
Iterable<FakeTimer> _refreshTimers(FakeAsync async) =>
    async.pendingTimers.where((timer) => timer.duration > Duration.zero);

void main() {
  _timeTests();
  _operationTests();

  group('表示する値', () {
    test('届くまでは、3 つの部分とも読み込み中で、お名前はない', () {
      final subject = _Subject();

      expect(subject.state.nextReservation.isLoading, isTrue);
      expect(subject.state.menus.isLoading, isTrue);
      expect(subject.state.hours.isLoading, isTrue);
      expect(subject.state.customerName, isNull);
    });

    test('届いたら、お名前・いちばん近いこれからの予約・公開中のメニュー・毎週の営業時間を持つ', () async {
      final subject = _Subject();
      await subject.settle();

      final state = subject.state;
      expect(state.customerName, '山田　花子');
      expect(state.nextReservation.requireValue?.id, 'today');
      expect(state.menus.requireValue, isNotEmpty);
      expect(
        state.menus.requireValue.every((menu) => menu.isPublished),
        isTrue,
      );
      expect(state.hours.requireValue.groups, isNotEmpty);
    });

    test('これからの予約がないときは、次回のご予約は null（空）', () async {
      final subject = _Subject(reservations: FakeReservationRepository());
      await subject.settle();

      expect(subject.state.nextReservation.hasValue, isTrue);
      expect(subject.state.nextReservation.requireValue, isNull);
    });

    test('公開中のメニューがないときは、メニューは空', () async {
      final subject = _Subject(
        menus: FakeMenuRepository(
          menus: const [
            Menu(
              id: 'm1',
              name: '非公開',
              durationMinutes: 30,
              priceYen: 1000,
              isPublished: false,
            ),
          ],
        ),
      );
      await subject.settle();

      expect(subject.state.menus.requireValue, isEmpty);
    });

    test('1 つの部分が失敗しても、ほかの部分は出せる', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      final subject = _Subject(reservations: reservations);
      await subject.settle();

      expect(subject.state.nextReservation.hasError, isTrue);
      expect(subject.state.menus.hasValue, isTrue);
      expect(subject.state.hours.hasValue, isTrue);
    });

    test('1 つの部分が読み込み中でも、ほかの部分は出せる', () async {
      final menus = FakeMenuRepository();
      menus.all.hold = true;
      final subject = _Subject(menus: menus);
      await subject.settle();

      expect(subject.state.menus.isLoading, isTrue);
      expect(subject.state.nextReservation.hasValue, isTrue);
      expect(subject.state.hours.hasValue, isTrue);
    });
  });
}

/// 操作（再試行・予約の流れへの入口）。
void _operationTests() {
  group('操作', () {
    test('次回のご予約の再試行は、予約だけを読み直す', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      final subject = _Subject(reservations: reservations);
      await subject.settle();
      final menuListens = subject.menus.all.listenCount;
      final hoursListens = subject.storeSettings.businessHours.listenCount;

      reservations.watched.error = null;
      subject.viewModel.retryNextReservation();
      await subject.settle();

      expect(subject.state.nextReservation.requireValue?.id, 'today');
      expect(subject.menus.all.listenCount, menuListens);
      expect(subject.storeSettings.businessHours.listenCount, hoursListens);
    });

    test('メニューの再試行は、メニューだけを読み直す', () async {
      final menus = FakeMenuRepository();
      menus.all.error = Exception('unavailable');
      final subject = _Subject(menus: menus);
      await subject.settle();
      expect(subject.state.menus.hasError, isTrue);
      final reservationListens = subject.reservations.watched.listenCount;
      final hoursListens = subject.storeSettings.businessHours.listenCount;

      menus.all.error = null;
      subject.viewModel.retryMenus();
      await subject.settle();

      expect(subject.state.menus.requireValue, isNotEmpty);
      expect(subject.reservations.watched.listenCount, reservationListens);
      expect(subject.storeSettings.businessHours.listenCount, hoursListens);
    });

    test('営業時間の再試行は、営業時間だけを読み直す', () async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.businessHours.error = Exception('unavailable');
      final subject = _Subject(storeSettings: storeSettings);
      await subject.settle();
      expect(subject.state.hours.hasError, isTrue);
      final reservationListens = subject.reservations.watched.listenCount;
      final menuListens = subject.menus.all.listenCount;

      storeSettings.businessHours.error = null;
      subject.viewModel.retryHours();
      await subject.settle();

      expect(subject.state.hours.requireValue.groups, isNotEmpty);
      expect(subject.reservations.watched.listenCount, reservationListens);
      expect(subject.menus.all.listenCount, menuListens);
    });

    test('予約の流れに最初から入ると、前に選んでいたものを外す', () async {
      final subject = _Subject();
      await subject.settle();
      final flow = subject.container.read(reservationFlowProvider.notifier);
      final menu = subject.state.menus.requireValue.first;
      flow.selectMenu(menu);
      expect(subject.container.read(reservationFlowProvider).menu, isNotNull);

      subject.viewModel.startReservation();

      expect(subject.container.read(reservationFlowProvider).menu, isNull);
    });
  });
}

/// 開いたまま時刻が進むときの表示（#202 テストの方針 1・要件 18）。
void _timeTests() {
  group('開いたまま時刻が進む', () {
    test('次回のご予約の開始時刻を過ぎると、次の予約に替わる', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);
        expect(subject.state.nextReservation.requireValue?.id, 'today');

        // 開始時刻の 1 秒前。
        subject.clock.current = DateTime.parse('2026-11-12T17:59:59+09:00');
        async
          ..elapse(const Duration(hours: 4) - const Duration(seconds: 1))
          ..elapse(Duration.zero);
        expect(subject.state.nextReservation.requireValue?.id, 'today');

        subject.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
        async
          ..elapse(const Duration(seconds: 1))
          ..elapse(Duration.zero);
        expect(subject.state.nextReservation.requireValue?.id, 'tomorrow');

        // 1 回求め直したあとも、次の時刻（明日の予約の開始時刻より早い、次の 0:00）に
        // 仕掛け直している。
        expect(
          _refreshTimers(async).single.duration,
          const Duration(hours: 6),
        );
        subject.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
        async
          ..elapse(const Duration(hours: 6))
          ..elapse(Duration.zero);
        expect(subject.state.nextReservation.requireValue?.id, 'tomorrow');

        // 0:00 のあとは、明日の予約の開始時刻に仕掛け直し、過ぎるとなくなる。
        expect(
          _refreshTimers(async).single.duration,
          const Duration(hours: 10),
        );
        subject.clock.current = DateTime.parse('2026-11-13T10:00:00+09:00');
        async
          ..elapse(const Duration(hours: 10))
          ..elapse(Duration.zero);
        expect(subject.state.nextReservation.requireValue, isNull);
      });
    });

    test('最後のこれからの予約の開始時刻を過ぎると、次回のご予約はなくなる', () {
      fakeAsync((async) {
        final subject = _Subject(
          reservations: FakeReservationRepository(
            reservations: [_reservation('today', '2026-11-12T18:00:00+09:00')],
          ),
        );
        _settle(async);
        expect(subject.state.nextReservation.requireValue?.id, 'today');

        subject.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
        async
          ..elapse(const Duration(hours: 4))
          ..elapse(Duration.zero);
        expect(subject.state.nextReservation.requireValue, isNull);
      });
    });

    // ホームで日付によって替わる表示は、次回のご予約（これからの予約か）だけで、
    // 開始時刻のタイマーで替わる。日が変わったときにも、その時刻で求め直す
    // （Android では、端末のスリープ中にタイマーが進まず、開始時刻を過ぎてから鳴ることがある）。
    test('日が変わると、その時刻で求め直す（開始時刻を過ぎた予約は、次回のご予約から外れる）', () {
      fakeAsync((async) {
        final subject = _Subject(
          reservations: FakeReservationRepository(
            reservations: [
              _reservation('tomorrow', '2026-11-13T10:00:00+09:00'),
              _reservation('later', '2026-11-20T10:00:00+09:00'),
            ],
          ),
        );
        _settle(async);
        expect(subject.state.nextReservation.requireValue?.id, 'tomorrow');
        // 仕掛けるのは、次の日本時間の 0:00（明日の予約の開始時刻より早い）。
        expect(
          _refreshTimers(async).single.duration,
          const Duration(hours: 10),
        );

        // 0:00 のタイマーが鳴ったときには、時計は明日の予約の開始時刻を過ぎていた。
        subject.clock.current = DateTime.parse('2026-11-13T10:30:00+09:00');
        async
          ..elapse(const Duration(hours: 10))
          ..elapse(Duration.zero);
        expect(subject.state.nextReservation.requireValue?.id, 'later');
      });
    });

    test('アプリが前面に戻ったとき（refresh）は、その時刻で求め直す', () async {
      final subject = _Subject();
      await subject.settle();
      expect(subject.state.nextReservation.requireValue?.id, 'today');

      subject.clock.current = DateTime.parse('2026-11-12T18:30:00+09:00');
      subject.viewModel.refresh();

      expect(subject.state.nextReservation.requireValue?.id, 'tomorrow');
    });

    test('画面を閉じたら、タイマーを残さない', () {
      fakeAsync((async) {
        final container = ProviderContainer.test(
          overrides: [
            ...fakeRepositoryOverrides(
              auth: FakeAuthRepository(signedInUser: _customer),
              reservations: FakeReservationRepository(
                reservations: _sampleReservations(),
              ),
            ),
            clockProvider.overrideWithValue(FixedClock(_now)),
          ],
        );
        final subscription = container.listen(homeViewModelProvider, (_, _) {});
        _settle(async);
        expect(_refreshTimers(async), isNotEmpty);

        subscription.close();
        _settle(async);
        expect(_refreshTimers(async), isEmpty);
      });
    });
  });
}
