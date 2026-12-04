// マイページの ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、偽物のリポジトリと固定の時計で、表示する値と操作を確かめる。
// 開いたまま時刻が進むときは、固定の時計の時刻を進め、タイマーは fake_async で進める
// （#202 技術的な決定 8）。
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/reservation/presentation/my_view_model.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fake_profile_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fixed_clock.dart';

const _uid = 'customer-1';

const _customer = AuthUser(
  uid: _uid,
  isAnonymous: true,
  displayName: 'ゲスト-A1B2',
);

const _profile = CustomerProfile(
  memberNumber: 123,
  fields: ProfileFields(lastName: '山田', firstName: '花子'),
);

/// 日本時間 2026-11-12（木）14:00。
final DateTime _now = DateTime.parse('2026-11-12T14:00:00+09:00');

Reservation _reservation(
  String id,
  String startAt, {
  ReservationStatus status = ReservationStatus.booked,
  CancelledBy? cancelledBy,
}) => Reservation(
  id: id,
  menuName: '全身整体',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: DateTime.parse(startAt),
  status: status,
  cancelledBy: cancelledBy,
);

List<Reservation> _sampleReservations() => [
  // 今日 18:00 の予約。
  _reservation('today', '2026-11-12T18:00:00+09:00'),
  _reservation('later', '2026-11-20T15:00:00+09:00'),
  _reservation('tomorrow', '2026-11-13T10:00:00+09:00'),
  // 開始時刻を過ぎた今日の予約（来店済み）。
  _reservation('started', '2026-11-12T10:00:00+09:00'),
  _reservation('past-booked', '2026-11-03T16:00:00+09:00'),
  _reservation(
    'cancelled',
    '2026-11-10T11:00:00+09:00',
    status: ReservationStatus.cancelled,
    cancelledBy: CancelledBy.customer,
  ),
];

/// ViewModel を動かす準備。fake_async で動かすときは、`fakeAsync` の中で作る
/// （外で作ると、タイマーが fake_async の時計で進まない）。
class _Subject {
  _Subject({
    FakeAuthRepository? auth,
    FakeReservationRepository? reservations,
    FakeProfileRepository? profiles,
    DateTime? now,
    List<Override> overrides = const [],
  }) : auth = auth ?? FakeAuthRepository(signedInUser: _customer),
       reservations =
           reservations ??
           FakeReservationRepository(reservations: _sampleReservations()),
       profiles = profiles ?? FakeProfileRepository(profiles: {_uid: _profile}),
       clock = FixedClock(now ?? _now) {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(
          auth: this.auth,
          reservations: this.reservations,
          profiles: this.profiles,
        ),
        clockProvider.overrideWithValue(clock),
        ...overrides,
      ],
    );
    // 画面を開く。画面が開いている間と同じく、購読を続ける（自動で破棄されないように）。
    subscription = container.listen(myViewModelProvider, (_, _) {});
  }

  final FakeAuthRepository auth;
  final FakeReservationRepository reservations;
  final FakeProfileRepository profiles;
  final FixedClock clock;
  late final ProviderContainer container;
  late final ProviderSubscription<MyUiState> subscription;

  MyUiState get state => container.read(myViewModelProvider);

  MyViewModel get viewModel => container.read(myViewModelProvider.notifier);

  /// ログイン状態・プロフィール・予約が届くまで待つ。
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

/// fake_async の中で、ログイン状態・プロフィール・予約が届くまで進める。
void _settle(FakeAsync async) {
  for (var i = 0; i < 10; i++) {
    async.elapse(Duration.zero);
  }
}

/// 表示を求め直すタイマー（Riverpod が破棄のために仕掛ける 0 秒のタイマーを除く）。
Iterable<FakeTimer> _refreshTimers(FakeAsync async) =>
    async.pendingTimers.where((timer) => timer.duration > Duration.zero);

extension on MyUiState {
  List<String> get upcomingIds => [
    for (final reservation in reservations.requireValue.upcoming)
      reservation.id,
  ];

  List<String> get pastIds => [
    for (final row in reservations.requireValue.past) row.reservation.id,
  ];

  ReservationDisplayStatus statusOf(String id) => reservations.requireValue.past
      .singleWhere((row) => row.reservation.id == id)
      .status;
}

void main() {
  _timeTests();
  _operationTests();

  group('表示する値', () {
    test('届くまでは、プロフィールも予約も読み込み中で、来店の回数は出さない', () {
      final subject = _Subject();

      expect(subject.state.profile.isLoading, isTrue);
      expect(subject.state.reservations.isLoading, isTrue);
      expect(subject.state.visitCount, isNull);
    });

    test('プロフィールと、近い順の「ご予約中」・新しい順の「予約履歴」と状態の印・来店の回数を出す', () async {
      final subject = _Subject();
      await subject.settle();

      final state = subject.state;
      expect(state.profile.requireValue, _profile);
      expect(state.upcomingIds, ['today', 'tomorrow', 'later']);
      expect(state.pastIds, ['started', 'cancelled', 'past-booked']);
      expect(state.statusOf('started'), ReservationDisplayStatus.visited);
      expect(state.statusOf('cancelled'), ReservationDisplayStatus.cancelled);
      expect(state.statusOf('past-booked'), ReservationDisplayStatus.visited);
      // 来店済みは started と past-booked の 2 件。キャンセル済みとこれからの予約は数えない。
      expect(state.visitCount, 2);
      expect(state.loggingOut, isFalse);
    });

    test('予約が 1 件もないときは、どちらも空で、来店の回数は 0', () async {
      final subject = _Subject(reservations: FakeReservationRepository());
      await subject.settle();

      expect(subject.state.upcomingIds, isEmpty);
      expect(subject.state.pastIds, isEmpty);
      expect(subject.state.visitCount, 0);
    });

    test('ログイン中のお客さんの予約を購読する', () async {
      final subject = _Subject();
      await subject.settle();

      expect(subject.reservations.watchedCustomerUids, contains(_uid));
    });

    test('予約の読み込み中は、プロフィールを出し、来店の回数は出さない', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.hold = true;
      final subject = _Subject(reservations: reservations);
      await subject.settle();

      expect(subject.state.profile.requireValue, _profile);
      expect(subject.state.reservations.isLoading, isTrue);
      expect(subject.state.visitCount, isNull);

      reservations.watched.release();
      await subject.settle();

      expect(subject.state.visitCount, 2);
    });

    test('予約の読み込みに失敗しても、プロフィールは出し、再試行で予約を読み直す', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      final subject = _Subject(reservations: reservations);
      await subject.settle();

      expect(subject.state.reservations.hasError, isTrue);
      expect(subject.state.visitCount, isNull);
      expect(subject.state.profile.requireValue, _profile);

      reservations.watched.error = null;
      subject.viewModel.retryReservations();
      // 読み直している間は、失敗ではなく読み込み中にする（AsyncSection と同じ）。
      expect(subject.state.reservations.isLoading, isTrue);
      expect(subject.state.reservations.hasError, isFalse);
      await subject.settle();

      expect(subject.state.upcomingIds, ['today', 'tomorrow', 'later']);
      expect(subject.state.visitCount, 2);
    });

    test('回数が出たあとに予約が読めなくなると、予約は失敗にし、回数は出さない', () async {
      final subject = _Subject();
      await subject.settle();
      expect(subject.state.visitCount, 2);

      subject.reservations.watched.emitError(Exception('unavailable'));
      await subject.settle();

      expect(subject.state.reservations.hasError, isTrue);
      expect(subject.state.reservations.hasValue, isFalse);
      expect(subject.state.visitCount, isNull);
    });

    test('プロフィールが読めなくなっても、予約は出し、再試行でプロフィールを読み直す', () async {
      final subject = _Subject();
      await subject.settle();

      subject.profiles.deleteProfile(_uid);
      await subject.settle();

      expect(subject.state.profile.hasError, isTrue);
      expect(subject.state.upcomingIds, ['today', 'tomorrow', 'later']);
      expect(subject.state.visitCount, 2);

      subject.profiles.putProfile(_uid, _profile);
      subject.viewModel.retryProfile();
      await subject.settle();

      expect(subject.state.profile.requireValue, _profile);
    });
  });
}

/// 開いたまま時刻が進むときの表示（#202 テストの方針 1、要件 21、#134 要件 33）。
void _timeTests() {
  group('開いたまま時刻が進む', () {
    test('予約の開始時刻の前は「ご予約中」で、開始時刻ちょうどに「予約履歴」の「来店済み」に移り、回数が増える', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);
        expect(subject.state.upcomingIds.first, 'today');

        // 開始時刻の 1 秒前。
        subject.clock.current = DateTime.parse('2026-11-12T17:59:59+09:00');
        async
          ..elapse(const Duration(hours: 4) - const Duration(seconds: 1))
          ..elapse(Duration.zero);
        expect(subject.state.upcomingIds.first, 'today');
        expect(subject.state.visitCount, 2);

        subject.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
        async
          ..elapse(const Duration(seconds: 1))
          ..elapse(Duration.zero);
        expect(subject.state.upcomingIds, ['tomorrow', 'later']);
        expect(subject.state.pastIds.first, 'today');
        expect(
          subject.state.statusOf('today'),
          ReservationDisplayStatus.visited,
        );
        expect(subject.state.visitCount, 3);
      });
    });

    test('鳴ったときに時計がまだ少し前でも、仕掛け直して、時計が追いついたら移す', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);

        subject.clock.current = DateTime.parse(
          '2026-11-12T18:00:00+09:00',
        ).subtract(const Duration(milliseconds: 1));
        async
          ..elapse(const Duration(hours: 4))
          ..elapse(Duration.zero);
        expect(subject.state.upcomingIds.first, 'today');

        subject.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
        async
          ..elapse(const Duration(milliseconds: 1))
          ..elapse(Duration.zero);
        expect(subject.state.pastIds.first, 'today');
      });
    });

    test('日が変わると（日本時間の 0:00）求め直し、0:00 に始まる予約を「予約履歴」に移す', () {
      fakeAsync((async) {
        final subject = _Subject(
          reservations: FakeReservationRepository(
            reservations: [
              _reservation('midnight', '2026-11-13T00:00:00+09:00'),
              _reservation('later', '2026-11-20T15:00:00+09:00'),
            ],
          ),
          now: DateTime.parse('2026-11-12T23:00:00+09:00'),
        );
        _settle(async);
        expect(subject.state.upcomingIds, ['midnight', 'later']);
        expect(_refreshTimers(async).single.duration, const Duration(hours: 1));

        subject.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
        async
          ..elapse(const Duration(hours: 1))
          ..elapse(Duration.zero);

        expect(subject.state.upcomingIds, ['later']);
        expect(subject.state.pastIds, ['midnight']);
        expect(subject.state.visitCount, 1);
        // 次の 0:00 に、また仕掛け直している。
        expect(
          _refreshTimers(async).single.duration,
          const Duration(hours: 24),
        );
      });
    });

    test('これからの予約がないときも、次の 0:00 に求め直す', () {
      fakeAsync((async) {
        _Subject(reservations: FakeReservationRepository());
        _settle(async);

        // 14:00 に開いたので、次の 0:00 まで 10 時間。
        expect(
          _refreshTimers(async).single.duration,
          const Duration(hours: 10),
        );
      });
    });

    test('予約のデータが更新されたあとも、開始時刻に移す', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);

        subject.reservations.publish();
        _settle(async);
        subject.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
        async
          ..elapse(const Duration(hours: 4))
          ..elapse(Duration.zero);

        expect(subject.state.pastIds.first, 'today');
      });
    });

    test('予約が読めない間は、タイマーを仕掛けない', () {
      fakeAsync((async) {
        final reservations = FakeReservationRepository(
          reservations: _sampleReservations(),
        );
        reservations.watched.error = Exception('unavailable');
        _Subject(reservations: reservations);
        _settle(async);

        expect(_refreshTimers(async), isEmpty);
      });
    });

    test('refresh で、その時点の時刻で分け直し、タイマーも仕掛け直す（アプリが前面に戻ったとき）', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);
        expect(_refreshTimers(async).single.duration, const Duration(hours: 4));

        // スリープ中はタイマーが進まず、時計だけが 18:30 に進んだ。
        subject.clock.current = DateTime.parse('2026-11-12T18:30:00+09:00');
        subject.viewModel.refresh();

        expect(subject.state.pastIds.first, 'today');
        // 次は、明日 10:00 の予約の開始時刻より前の、次の 0:00（5 時間 30 分後）。
        expect(
          _refreshTimers(async).single.duration,
          const Duration(hours: 5, minutes: 30),
        );
      });
    });

    test('購読したままコンテナを破棄しても、タイマーを残さない', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);
        expect(_refreshTimers(async), isNotEmpty);

        subject.container.dispose();

        expect(_refreshTimers(async), isEmpty);
      });
    });

    test('画面を閉じると（最後の購読がなくなると）タイマーを止め、自動で破棄される', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);
        expect(_refreshTimers(async), isNotEmpty);

        subject.subscription.close();
        expect(_refreshTimers(async), isEmpty);

        _settle(async);
        expect(subject.container.exists(myViewModelProvider), isFalse);
        expect(_refreshTimers(async), isEmpty);
      });
    });

    test('購読がなくなってから破棄される前にまた購読されたら、仕掛け直す', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);

        subject.subscription.close();
        expect(_refreshTimers(async), isEmpty);
        subject.container.listen(myViewModelProvider, (_, _) {});

        expect(_refreshTimers(async).single.duration, const Duration(hours: 4));
      });
    });
  });
}

/// 操作（#202 要件 14・15・22）。
void _operationTests() {
  group('予約の流れへの入口', () {
    test('startReservation で、予約の流れを最初から始め直す', () async {
      final subject = _Subject();
      await subject.settle();
      subject.container
          .read(reservationFlowProvider.notifier)
          .selectMenu(seedMenus[0]);

      subject.viewModel.startReservation();

      expect(subject.container.read(reservationFlowProvider).menu, isNull);
    });
  });

  group('ログアウト', () {
    test('匿名のアカウントは、確認の本文を匿名のアカウント向けにする', () async {
      final subject = _Subject();
      await subject.settle();

      expect(subject.viewModel.isAnonymousOrUnknown, isTrue);
    });

    test('メールアドレスのアカウントは、確認の本文をメールアドレス向けにする', () async {
      final subject = _Subject(
        auth: FakeAuthRepository(
          signedInUser: const AuthUser(
            uid: _uid,
            isAnonymous: false,
            email: 'c@example.com',
            displayName: '山田 花子',
          ),
        ),
      );
      await subject.settle();

      expect(subject.viewModel.isAnonymousOrUnknown, isFalse);
    });

    test('logout でログアウトし、true を返す', () async {
      final subject = _Subject();
      await subject.settle();

      final result = await subject.viewModel.logout();

      expect(result, isTrue);
      expect(
        subject.auth.calls.where((call) => call == 'signOut'),
        hasLength(1),
      );
    });

    test('ログアウトに失敗したら、false を返し、処理中を戻す', () async {
      final subject = _Subject();
      await subject.settle();
      subject.auth.signOutError = const AuthNetworkException();

      final result = await subject.viewModel.logout();

      expect(result, isFalse);
      expect(subject.state.loggingOut, isFalse);
    });

    test('ログアウトの処理が投げても、処理中を戻し、次の logout を受け付ける', () async {
      final subject = _Subject(
        overrides: [authServiceProvider.overrideWith(_ThrowingAuthService.new)],
      );
      await subject.settle();

      await expectLater(subject.viewModel.logout(), throwsStateError);

      expect(subject.state.loggingOut, isFalse);
      await expectLater(subject.viewModel.logout(), throwsStateError);
    });

    test('処理中は loggingOut で、二度呼んでもログアウトは 1 回だけ（二度目は null）', () async {
      final subject = _Subject();
      await subject.settle();
      final gate = subject.auth.signOutGate = Completer<void>();

      final first = subject.viewModel.logout();
      expect(subject.state.loggingOut, isTrue);
      final second = await subject.viewModel.logout();

      expect(second, isNull);
      gate.complete();
      expect(await first, isTrue);
      expect(
        subject.auth.calls.where((call) => call == 'signOut'),
        hasLength(1),
      );
    });

    test('処理中に予約やプロフィールが更新されても、処理中のまま', () async {
      final subject = _Subject();
      await subject.settle();
      final gate = subject.auth.signOutGate = Completer<void>();

      final first = subject.viewModel.logout();
      subject.reservations.publish();
      subject.profiles.changeProfile(
        _uid,
        const ProfileFields(lastName: '鈴木', firstName: '一郎'),
      );
      await subject.settle();

      expect(subject.state.loggingOut, isTrue);
      expect(await subject.viewModel.logout(), isNull);

      gate.complete();
      await first;
      expect(
        subject.auth.calls.where((call) => call == 'signOut'),
        hasLength(1),
      );
    });

    test('ログアウトの間に画面を閉じて破棄されても、ログアウトを続けて結果を返す', () async {
      final subject = _Subject();
      await subject.settle();
      final gate = subject.auth.signOutGate = Completer<void>();

      final first = subject.viewModel.logout();
      subject.subscription.close();
      await subject.settle();
      expect(subject.container.exists(myViewModelProvider), isFalse);

      gate.complete();

      expect(await first, isTrue);
      expect(subject.auth.calls, contains('signOut'));
    });
  });
}

/// ログアウトの処理が投げる認証のサービス（今の `AuthService.logout` は投げないが、
/// 投げても処理中が残らないことを確かめる）。
class _ThrowingAuthService extends AuthService {
  _ThrowingAuthService(super.ref);

  @override
  Future<bool> logout() async => throw StateError('logout failed');
}
