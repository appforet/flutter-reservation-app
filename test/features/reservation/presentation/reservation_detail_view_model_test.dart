// 予約詳細の ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、偽物のリポジトリと固定の時計で、表示する値と操作を確かめる。
// 開いたまま時刻が進むときは、固定の時計の時刻を進め、タイマーは fake_async で進める
// （#202 技術的な決定 8）。
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_detail_view_model.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/fixed_clock.dart';
import '../../../support/recording_logger.dart';

const _customer = AuthUser(
  uid: 'customer-1',
  isAnonymous: true,
  displayName: 'ゲスト-A1B2',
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
  // 今日 18:00 の予約（キャンセル受付期限は過ぎている）。
  _reservation('today', '2026-11-12T18:00:00+09:00'),
  // 明日 10:00 の予約。
  _reservation('tomorrow', '2026-11-13T10:00:00+09:00'),
  _reservation(
    'cancelled',
    '2026-11-20T15:00:00+09:00',
    status: ReservationStatus.cancelled,
    cancelledBy: CancelledBy.customer,
  ),
];

/// ViewModel を動かす準備。fake_async で動かすときは、`fakeAsync` の中で作る
/// （外で作ると、タイマーが fake_async の時計で進まない）。
class _Subject {
  _Subject(
    this.reservationId, {
    FakeReservationRepository? reservations,
    FakeStoreSettingsRepository? storeSettings,
    DateTime? now,
  }) : reservations =
           reservations ??
           FakeReservationRepository(reservations: _sampleReservations()),
       storeSettings = storeSettings ?? FakeStoreSettingsRepository(),
       clock = FixedClock(now ?? _now) {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(
          auth: auth,
          reservations: this.reservations,
          storeSettings: this.storeSettings,
        ),
        clockProvider.overrideWithValue(clock),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
    // 画面を開く。画面が開いている間と同じく、購読を続ける（自動で破棄されないように）。
    subscription = container.listen(
      reservationDetailViewModelProvider(reservationId),
      (_, _) {},
    );
  }

  final String reservationId;
  final auth = FakeAuthRepository(signedInUser: _customer);
  final FakeReservationRepository reservations;
  final FakeStoreSettingsRepository storeSettings;
  final FixedClock clock;
  final logger = RecordingLogger();
  late final ProviderContainer container;
  late final ProviderSubscription<AsyncValue<ReservationDetailUiState>>
  subscription;

  AsyncValue<ReservationDetailUiState> get state =>
      container.read(reservationDetailViewModelProvider(reservationId));

  /// 見つかった予約の表示する値。
  ReservationDetailFound get found =>
      state.requireValue as ReservationDetailFound;

  ReservationDetailViewModel get viewModel => container.read(
    reservationDetailViewModelProvider(reservationId).notifier,
  );

  /// ログイン状態・予約・予約の決まりが届くまで待つ。
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

/// fake_async の中で、ログイン状態・予約・予約の決まりが届くまで進める。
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
  _cancelTests();

  group('表示する値', () {
    test('届くまでは、読み込み中', () {
      final subject = _Subject('tomorrow');

      expect(subject.state.isLoading, isTrue);
    });

    test('予約の読み込みに失敗したら失敗にし、再試行で読み直す', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      final subject = _Subject('tomorrow', reservations: reservations);
      await subject.settle();

      expect(subject.state.hasError, isTrue);

      reservations.watched.error = null;
      subject.viewModel.retry();
      await subject.settle();

      expect(subject.found.reservation.id, 'tomorrow');
    });

    test('予約の決まりの設定を読めないときは、既定の値で動かず失敗にし、再試行で読み直す（#112 要件 20）', () async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.bookingRules.error = Exception('unavailable');
      final subject = _Subject('tomorrow', storeSettings: storeSettings);
      await subject.settle();

      expect(subject.state.hasError, isTrue);

      storeSettings.bookingRules.error = null;
      subject.viewModel.retry();
      await subject.settle();

      expect(subject.found.canCancel, isTrue);
    });

    test('ない ID の予約は、見つからない', () async {
      final subject = _Subject('unknown');
      await subject.settle();

      expect(subject.state.requireValue, isA<ReservationDetailNotFound>());
    });

    test('予約が 1 件もないときも、見つからない', () async {
      final subject = _Subject(
        'tomorrow',
        reservations: FakeReservationRepository(),
      );
      await subject.settle();

      expect(subject.state.requireValue, isA<ReservationDetailNotFound>());
    });

    test('これからの予約は、「予約確定」で、キャンセルでき、期限の案内の時刻は前日 23:59', () async {
      final subject = _Subject('tomorrow');
      await subject.settle();

      final found = subject.found;
      expect(found.reservation.id, 'tomorrow');
      expect(found.status, ReservationDisplayStatus.upcoming);
      expect(found.canCancel, isTrue);
      expect(found.cancelling, isFalse);
      expect(
        found.cancelLastMinute,
        DateTime.parse('2026-11-12T23:59:00+09:00'),
      );
    });

    test('予約日の当日は、キャンセルできない', () async {
      final subject = _Subject('today');
      await subject.settle();

      expect(subject.found.status, ReservationDisplayStatus.upcoming);
      expect(subject.found.canCancel, isFalse);
    });

    test('キャンセルした予約は、「キャンセル」で、キャンセルできない', () async {
      final subject = _Subject('cancelled');
      await subject.settle();

      expect(subject.found.status, ReservationDisplayStatus.cancelled);
      expect(subject.found.canCancel, isFalse);
    });

    test('開いている間にスタッフが設定を変えると、期限の案内の時刻とキャンセルできるかが替わる', () async {
      final storeSettings = FakeStoreSettingsRepository();
      final subject = _Subject('tomorrow', storeSettings: storeSettings);
      await subject.settle();
      expect(subject.found.canCancel, isTrue);

      // 前日12時（今日 12:00 で、もう過ぎている）にする。
      storeSettings.bookingRules.emit(
        BookingRules.defaults.copyWith(customerCancelDeadlineHour: 12),
      );
      await subject.settle();

      expect(subject.found.canCancel, isFalse);
      expect(
        subject.found.cancelLastMinute,
        DateTime.parse('2026-11-12T11:59:00+09:00'),
      );
    });
  });
}

/// 開いたまま時刻が進むときの表示（#202 テストの方針 1、#112 要件 16、要件 21）。
void _timeTests() {
  group('開いたまま時刻が進む', () {
    test('キャンセル受付期限（前日18時）の前はキャンセルでき、期限になるとできなくなる', () {
      fakeAsync((async) {
        final subject = _Subject(
          'tomorrow',
          storeSettings: FakeStoreSettingsRepository(
            rules: BookingRules.defaults.copyWith(
              customerCancelDeadlineHour: 18,
            ),
          ),
        );
        _settle(async);
        expect(subject.found.canCancel, isTrue);

        // 期限の 1 秒前。
        subject.clock.current = DateTime.parse('2026-11-12T17:59:59+09:00');
        async
          ..elapse(const Duration(hours: 4) - const Duration(seconds: 1))
          ..elapse(Duration.zero);
        expect(subject.found.canCancel, isTrue);

        subject.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
        async
          ..elapse(const Duration(seconds: 1))
          ..elapse(Duration.zero);
        expect(subject.found.canCancel, isFalse);
        expect(subject.found.status, ReservationDisplayStatus.upcoming);
      });
    });

    test('予約の開始時刻の前は「予約確定」で、開始時刻になると「来店済み」になる', () {
      fakeAsync((async) {
        final subject = _Subject('today');
        _settle(async);
        expect(subject.found.status, ReservationDisplayStatus.upcoming);

        subject.clock.current = DateTime.parse('2026-11-12T17:59:59+09:00');
        async
          ..elapse(const Duration(hours: 4) - const Duration(seconds: 1))
          ..elapse(Duration.zero);
        expect(subject.found.status, ReservationDisplayStatus.upcoming);

        subject.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
        async
          ..elapse(const Duration(seconds: 1))
          ..elapse(Duration.zero);
        expect(subject.found.status, ReservationDisplayStatus.visited);
      });
    });

    // 予約の決まりの既定（前日24時）では、キャンセル受付期限が予約日の 0:00 と重なる。
    // この画面で日が変わって替わる表示は、この期限だけ（0:00 に鳴ること自体は、
    // refresh_scheduler_test.dart で確かめている）。
    test('日が変わると（予約日の 0:00。既定のキャンセル受付期限と同じ時刻）、キャンセルできなくなる', () {
      fakeAsync((async) {
        final subject = _Subject('tomorrow');
        _settle(async);
        expect(subject.found.canCancel, isTrue);

        subject.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
        async
          ..elapse(const Duration(hours: 10))
          ..elapse(Duration.zero);
        expect(subject.found.canCancel, isFalse);
      });
    });

    test('鳴ったときに時計がまだ少し前でも、仕掛け直して、時計が追いついたら替わる', () {
      fakeAsync((async) {
        final subject = _Subject('tomorrow');
        _settle(async);

        // タイマーは鳴ったが、時計はまだ 0:00 の 1 秒前。
        subject.clock.current = DateTime.parse('2026-11-12T23:59:59+09:00');
        async
          ..elapse(const Duration(hours: 10))
          ..elapse(Duration.zero);
        expect(subject.found.canCancel, isTrue);

        subject.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
        async
          ..elapse(const Duration(seconds: 1))
          ..elapse(Duration.zero);
        expect(subject.found.canCancel, isFalse);
      });
    });

    test('予約のデータが更新されたあとも、期限で表示が替わる', () {
      fakeAsync((async) {
        final subject = _Subject('tomorrow');
        _settle(async);

        subject.reservations.publish();
        _settle(async);
        subject.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
        async
          ..elapse(const Duration(hours: 10))
          ..elapse(Duration.zero);

        expect(subject.found.canCancel, isFalse);
      });
    });

    test('refresh で、その時点の時刻で求め直す（アプリが前面に戻ったとき）', () async {
      final subject = _Subject('tomorrow');
      await subject.settle();

      // スリープ中はタイマーが進まず、時計だけが進んだ。
      subject.clock.current = DateTime.parse('2026-11-13T00:30:00+09:00');
      subject.viewModel.refresh();

      expect(subject.found.canCancel, isFalse);
    });

    test('refresh で、タイマーもその時点の時刻から仕掛け直す（スリープのあと）', () {
      fakeAsync((async) {
        final subject = _Subject('tomorrow');
        _settle(async);
        // 14:00 に開いたので、次の 0:00（期限）まで 10 時間。
        expect(
          _refreshTimers(async).single.duration,
          const Duration(hours: 10),
        );

        // スリープ中はタイマーが進まず、時計だけが 23:00 に進んだ。
        subject.clock.current = DateTime.parse('2026-11-12T23:00:00+09:00');
        subject.viewModel.refresh();

        expect(_refreshTimers(async).single.duration, const Duration(hours: 1));
      });
    });

    test('購読したままコンテナを破棄しても、タイマーを残さない', () {
      fakeAsync((async) {
        final subject = _Subject('tomorrow');
        _settle(async);
        expect(_refreshTimers(async), isNotEmpty);

        subject.container.dispose();

        expect(_refreshTimers(async), isEmpty);
      });
    });

    test('ViewModel が自動で破棄されると、タイマーを止める', () {
      fakeAsync((async) {
        final subject = _Subject('tomorrow');
        _settle(async);
        expect(subject.found.canCancel, isTrue);
        expect(_refreshTimers(async), isNotEmpty);

        // 画面を閉じたら（最後の購読がなくなったら）、破棄を待たずに止める。
        subject.subscription.close();
        expect(_refreshTimers(async), isEmpty);

        _settle(async);
        expect(
          subject.container.exists(
            reservationDetailViewModelProvider('tomorrow'),
          ),
          isFalse,
        );
        expect(_refreshTimers(async), isEmpty);
      });
    });

    test('購読がなくなってから破棄される前にまた購読されたら、仕掛け直す', () {
      fakeAsync((async) {
        final subject = _Subject('tomorrow');
        _settle(async);

        subject.subscription.close();
        expect(_refreshTimers(async), isEmpty);
        subject.container.listen(
          reservationDetailViewModelProvider('tomorrow'),
          (_, _) {},
        );
        expect(_refreshTimers(async), hasLength(1));

        subject.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
        async.elapse(const Duration(hours: 10));
        _settle(async);
        expect(subject.found.canCancel, isFalse);
      });
    });

    test('購読がない間に期限を過ぎていたら、また購読されたときにすぐ替わる', () {
      fakeAsync((async) {
        final subject = _Subject('tomorrow');
        _settle(async);
        expect(subject.found.canCancel, isTrue);

        subject.subscription.close();
        subject.clock.current = DateTime.parse('2026-11-13T00:30:00+09:00');
        subject.container.listen(
          reservationDetailViewModelProvider('tomorrow'),
          (_, _) {},
        );
        _settle(async);

        expect(subject.found.canCancel, isFalse);
      });
    });
  });
}

/// キャンセルの操作（要件 35・36・59〜63）。
void _cancelTests() {
  group('キャンセル', () {
    test('成功したら succeeded を返し、お客さんとしてキャンセルする', () async {
      final subject = _Subject('tomorrow');
      await subject.settle();

      final result = await subject.viewModel.cancel(
        subject.found.reservation,
      );

      expect(result, isA<ReservationDetailCancelSucceeded>());
      expect(subject.reservations.cancelCalls, [
        (reservationId: 'tomorrow', cancelledBy: CancelledBy.customer),
      ]);
      expect(subject.found.cancelling, isFalse);
    });

    test('失敗したら、失敗を返す', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..nextCancelError = const WriteNetworkException();
      final subject = _Subject('tomorrow', reservations: reservations);
      await subject.settle();

      final result = await subject.viewModel.cancel(
        subject.found.reservation,
      );

      expect(
        result,
        isA<ReservationDetailCancelFailed>().having(
          (failed) => failed.error,
          'error',
          isA<WriteNetworkException>(),
        ),
      );
      expect(subject.found.cancelling, isFalse);
    });

    test('確認の間に期限を過ぎていたら、何もせず null を返し、キャンセルできない表示に替える', () async {
      final subject = _Subject('tomorrow');
      await subject.settle();
      final reservation = subject.found.reservation;

      subject.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
      final result = await subject.viewModel.cancel(reservation);

      expect(result, isNull);
      expect(subject.reservations.cancelCalls, isEmpty);
      expect(subject.found.canCancel, isFalse);
    });

    test('処理中は cancelling で、二度目は何もせず null を返す（書き込みは 1 回）', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..cancelGate = Completer<void>();
      final subject = _Subject('tomorrow', reservations: reservations);
      await subject.settle();
      final reservation = subject.found.reservation;

      final first = subject.viewModel.cancel(reservation);
      await subject.settle();
      expect(subject.found.cancelling, isTrue);

      final second = await subject.viewModel.cancel(reservation);
      expect(second, isNull);

      reservations.cancelGate!.complete();
      expect(await first, isA<ReservationDetailCancelSucceeded>());
      expect(reservations.cancelCalls, hasLength(1));
    });

    test('処理中に予約のデータが更新されても、処理中のまま', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..cancelGate = Completer<void>();
      final subject = _Subject('tomorrow', reservations: reservations);
      await subject.settle();

      final cancelling = subject.viewModel.cancel(subject.found.reservation);
      await subject.settle();
      reservations.publish();
      await subject.settle();

      expect(subject.found.cancelling, isTrue);

      reservations.cancelGate!.complete();
      await cancelling;
      expect(subject.found.cancelling, isFalse);
    });

    test('処理中に画面を閉じても（ViewModel が破棄されても）、書き込みは続き、結果を返す', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..cancelGate = Completer<void>();
      final subject = _Subject('tomorrow', reservations: reservations);
      await subject.settle();

      final cancelling = subject.viewModel.cancel(subject.found.reservation);
      await subject.settle();
      subject.subscription.close();
      await subject.settle();
      reservations.cancelGate!.complete();

      expect(await cancelling, isA<ReservationDetailCancelSucceeded>());
      expect(reservations.cancelCalls, hasLength(1));
    });

    test('認証の失効のあとのログアウトは、画面を閉じたあとでも呼べる', () async {
      final subject = _Subject('tomorrow');
      await subject.settle();
      final viewModel = subject.viewModel;

      subject.subscription.close();
      await subject.settle();
      await viewModel.signOutAfterSessionExpired();

      expect(subject.auth.calls, contains('signOut'));
    });

    test('ログアウトできなかったときは、記録して、失敗を投げる', () async {
      final subject = _Subject('tomorrow');
      await subject.settle();
      subject.auth.signOutError = const AuthNetworkException();

      await expectLater(
        subject.viewModel.signOutAfterSessionExpired(),
        throwsA(isA<AuthNetworkException>()),
      );
      expect(subject.logger.errors, ['認証の失効のあと、ログアウトできませんでした']);
    });
  });
}
