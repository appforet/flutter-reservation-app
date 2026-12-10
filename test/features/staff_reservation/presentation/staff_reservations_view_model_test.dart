// スタッフの予約一覧の ViewModel の単体テスト（#202 テストの方針 1・2）。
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
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/staff_reservation/presentation/staff_reservations_view_model.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_availability_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/fixed_clock.dart';
import '../../../support/recording_logger.dart';

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

/// 日本時間 2026-11-12（木）14:00。その週は 11-09（月、定休日）〜11-15（日）。
final DateTime _now = DateTime.parse('2026-11-12T14:00:00+09:00');

const _today = JstDate(2026, 11, 12);

Reservation _reservation(
  String id,
  String startAt, {
  ReservationStatus status = ReservationStatus.booked,
  CancelledBy? cancelledBy,
}) => Reservation(
  id: id,
  menuName: '全身整体コース',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: DateTime.parse(startAt),
  status: status,
  customerName: '山田 花子',
  cancelledBy: cancelledBy,
);

/// 今日の 4 件と、次の日の 1 件。
///
/// 今（14:00）から見て、10:00 は来店済み、13:00 はキャンセル済み、15:00・18:00 は
/// これからの予約（予約確定）。
List<Reservation> _sampleReservations() => [
  _reservation('visited', '2026-11-12T10:00:00+09:00'),
  _reservation(
    'cancelled',
    '2026-11-12T13:00:00+09:00',
    status: ReservationStatus.cancelled,
    cancelledBy: CancelledBy.customer,
  ),
  _reservation('upcoming-15', '2026-11-12T15:00:00+09:00'),
  _reservation('upcoming-18', '2026-11-12T18:00:00+09:00'),
  _reservation('tomorrow', '2026-11-13T11:00:00+09:00'),
];

/// ViewModel を動かす準備。fake_async で動かすときは、`fakeAsync` の中で作る。
class _Subject {
  _Subject({
    FakeReservationRepository? reservations,
    FakeStoreSettingsRepository? storeSettings,
    FakeAvailabilityRepository? availability,
    DateTime? now,
  }) : reservations =
           reservations ??
           FakeReservationRepository(reservations: _sampleReservations()),
       storeSettings = storeSettings ?? FakeStoreSettingsRepository(),
       availability = availability ?? FakeAvailabilityRepository(),
       clock = FixedClock(now ?? _now) {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(
          auth: auth,
          reservations: this.reservations,
          storeSettings: this.storeSettings,
          availability: this.availability,
        ),
        clockProvider.overrideWithValue(clock),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
    // 画面を開く。画面が開いている間と同じく、購読を続ける。
    subscription = container.listen(provider, (_, _) {});
  }

  final auth = FakeAuthRepository(signedInUser: _staff);
  final FakeReservationRepository reservations;
  final FakeStoreSettingsRepository storeSettings;
  final FakeAvailabilityRepository availability;
  final FixedClock clock;
  final logger = RecordingLogger();
  late final ProviderContainer container;
  late final ProviderSubscription<StaffReservationsUiState> subscription;

  /// この ViewModel の画面（開いた画面ごとに別の値を渡す。#278）。
  final StaffReservationsViewModelProvider provider =
      staffReservationsViewModelProvider(Object());

  StaffReservationsUiState get state => container.read(provider);

  StaffDayReservations get day => state.day.requireValue;

  StaffReservationsViewModel get viewModel => container.read(provider.notifier);

  /// 予約・営業時間・休業日・担当者・占有の記録が届くまで待つ。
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

List<String> _ids(StaffDayReservations day) => [
  for (final item in day.shown) item.reservation.id,
];

void main() {
  _dateTests();
  _timeTests();
  _cancelTests();

  group('表示する値', () {
    test('届くまでは、予約も空きの枠数も読み込み中', () {
      final subject = _Subject();

      expect(subject.state.day.isLoading, isTrue);
      expect(subject.state.openSlotCount.isLoading, isTrue);
      expect(subject.state.cancellingId, isNull);
    });

    test('予約の読み込みに失敗したら失敗にし、再試行で読み直す', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      final subject = _Subject(reservations: reservations);
      await subject.settle();

      expect(subject.state.day.hasError, isTrue);

      reservations.watched.error = null;
      subject.viewModel.retry();
      await subject.settle();

      expect(_ids(subject.day), hasLength(4));
    });

    test('予約がない日は、空', () async {
      final subject = _Subject(reservations: FakeReservationRepository());
      await subject.settle();

      expect(subject.day.shown, isEmpty);
      expect(subject.day.allCount, 0);
      expect(subject.day.bookedCount, 0);
    });

    test('選んだ日の予約を、開始時刻の順に、今の時刻での表示とキャンセルできるかと出す', () async {
      final subject = _Subject();
      await subject.settle();

      final items = subject.day.shown;
      expect(_ids(subject.day), [
        'visited',
        'cancelled',
        'upcoming-15',
        'upcoming-18',
      ]);
      expect(
        [for (final item in items) item.status],
        [
          ReservationDisplayStatus.visited,
          ReservationDisplayStatus.cancelled,
          ReservationDisplayStatus.upcoming,
          ReservationDisplayStatus.upcoming,
        ],
      );
      expect(
        [for (final item in items) item.canCancel],
        [
          false,
          false,
          true,
          true,
        ],
      );
      expect(subject.day.allCount, 4);
      // 予約済み（来店済みを含み、キャンセル済みを除く）。
      expect(subject.day.bookedCount, 3);
      expect(subject.day.statusCounts, {
        ReservationDisplayStatus.upcoming: 2,
        ReservationDisplayStatus.visited: 1,
        ReservationDisplayStatus.cancelled: 1,
      });
    });

    test('状態で絞り込むと、その状態の予約だけを出し、件数はすべての予約で数える', () async {
      final subject = _Subject();
      await subject.settle();

      subject.viewModel.selectFilter(ReservationDisplayStatus.upcoming);

      expect(subject.state.filter, ReservationDisplayStatus.upcoming);
      expect(_ids(subject.day), ['upcoming-15', 'upcoming-18']);
      expect(subject.day.allCount, 4);

      subject.viewModel.selectFilter(null);

      expect(subject.state.filter, isNull);
      expect(_ids(subject.day), hasLength(4));
    });

    test('空きの枠数は、今より後の空いた 30 分の枠を数える', () async {
      // 14:00 から 19:00 まで（seedBusinessHours の木曜）のうち、15:00 を埋める。
      final availability = FakeAvailabilityRepository(
        slots: [
          OccupiedSlot(
            startAt: DateTime.parse('2026-11-12T15:00:00+09:00'),
            reservationId: 'upcoming-15',
          ),
        ],
      );
      final subject = _Subject(availability: availability);
      await subject.settle();
      final all = _Subject();
      await all.settle();

      expect(subject.state.openSlotCount.requireValue, greaterThan(0));
      expect(
        subject.state.openSlotCount.requireValue,
        all.state.openSlotCount.requireValue - 1,
      );
    });

    test('空きの枠数を読み込めなかったら失敗にし、予約は出したまま、再試行で読み直す', () async {
      final availability = FakeAvailabilityRepository();
      availability.occupied.error = Exception('unavailable');
      final subject = _Subject(availability: availability);
      await subject.settle();

      expect(subject.state.openSlotCount.hasError, isTrue);
      expect(_ids(subject.day), hasLength(4));

      availability.occupied.error = null;
      subject.viewModel.retrySlots();
      await subject.settle();

      expect(subject.state.openSlotCount.hasValue, isTrue);
      expect(subject.state.openSlotCount.hasError, isFalse);
    });

    test('週の札は、月曜〜日曜に、予約済みの件数と、定休日・休業日を出す', () async {
      final storeSettings = FakeStoreSettingsRepository(
        closedDates: {const JstDate(2026, 11, 14)},
      );
      final subject = _Subject(storeSettings: storeSettings);
      await subject.settle();

      final week = subject.state.week;
      expect(
        [for (final day in week) day.date],
        [
          for (var d = 9; d <= 15; d++) JstDate(2026, 11, d),
        ],
      );
      expect([for (final day in week) day.count], [0, 0, 0, 3, 1, 0, 0]);
      // 月曜は定休日、14 日は休業日。
      expect(
        [for (final day in week) day.closed],
        [
          true,
          false,
          false,
          false,
          false,
          true,
          false,
        ],
      );
    });

    test('ある日の予約だけ読み込めないときは、その日の札の件数を出さない', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..failingDates.add(const JstDate(2026, 11, 13));
      final subject = _Subject(reservations: reservations);
      await subject.settle();

      final counts = [for (final day in subject.state.week) day.count];
      expect(counts[3], 3);
      expect(counts[4], isNull);
    });
  });
}

/// 日付の切り替え（#202 Acceptance criteria、要件 44）。
void _dateTests() {
  group('日付の切り替え', () {
    test('最初は今日を選んでいる', () async {
      final subject = _Subject();
      await subject.settle();

      expect(subject.state.today, _today);
      expect(subject.state.selectedDate, _today);
    });

    test('日付を選ぶと、その日の予約に切り替わる', () async {
      final subject = _Subject();
      await subject.settle();

      subject.viewModel.selectDate(const JstDate(2026, 11, 13));
      await subject.settle();

      expect(subject.state.selectedDate, const JstDate(2026, 11, 13));
      expect(subject.state.today, _today);
      expect(_ids(subject.day), ['tomorrow']);
    });

    test('前の週・次の週で、7 日ずつずらし、週の札もその週にする', () async {
      final subject = _Subject();
      await subject.settle();

      subject.viewModel.previousWeek();
      await subject.settle();

      expect(subject.state.selectedDate, const JstDate(2026, 11, 5));
      expect(subject.state.week.first.date, const JstDate(2026, 11, 2));
      expect(subject.day.shown, isEmpty);

      subject.viewModel
        ..nextWeek()
        ..nextWeek();
      await subject.settle();

      expect(subject.state.selectedDate, const JstDate(2026, 11, 19));
      expect(subject.state.week.first.date, const JstDate(2026, 11, 16));
    });

    test('画面を閉じて開き直すと、今日に戻る', () async {
      final subject = _Subject();
      await subject.settle();
      subject.viewModel.selectDate(const JstDate(2026, 11, 20));

      // 画面を閉じる（最後の購読がなくなり、自動で破棄される）。
      subject.subscription.close();
      await subject.settle();
      subject.container.listen(subject.provider, (_, _) {});

      expect(subject.state.selectedDate, _today);
    });

    test('開いた画面ごとに、別の日付・絞り込み・処理中を持つ（閉じている途中に、もう一度開いたとき。#278）', () async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..cancelGate = Completer<void>();
      final subject = _Subject(reservations: reservations);
      await subject.settle();
      subject.viewModel
        ..selectDate(const JstDate(2026, 11, 13))
        ..selectFilter(ReservationDisplayStatus.upcoming);
      await subject.settle();
      final cancelling = subject.viewModel.cancel(
        subject.day.shown.first.reservation,
      );
      await subject.settle();

      // 前の画面が閉じきる前に、もう一度開いた。
      final provider = staffReservationsViewModelProvider(Object());
      subject.container.listen(provider, (_, _) {});
      await subject.settle();

      final reopened = subject.container.read(provider);
      expect(reopened.selectedDate, _today);
      expect(reopened.filter, isNull);
      expect(reopened.cancellingId, isNull);
      expect(subject.state.selectedDate, const JstDate(2026, 11, 13));
      expect(subject.state.cancellingId, isNotNull);

      reservations.cancelGate!.complete();
      await cancelling;
    });

    test('絞り込みは、日付を変えても残る', () async {
      final subject = _Subject();
      await subject.settle();

      subject.viewModel
        ..selectFilter(ReservationDisplayStatus.upcoming)
        ..selectDate(const JstDate(2026, 11, 13));
      await subject.settle();

      expect(subject.state.filter, ReservationDisplayStatus.upcoming);
      expect(_ids(subject.day), ['tomorrow']);
    });
  });
}

/// 開いたまま時刻が進むときの表示（#202 テストの方針 1、要件 46）。
void _timeTests() {
  group('開いたまま時刻が進む', () {
    test('予約の開始時刻になると、「来店済み」にして、キャンセルできなくする', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);
        final before = subject.day.shown.firstWhere(
          (item) => item.reservation.id == 'upcoming-15',
        );
        expect(before.canCancel, isTrue);

        subject.clock.current = DateTime.parse('2026-11-12T15:00:00+09:00');
        async
          ..elapse(const Duration(hours: 1))
          ..elapse(Duration.zero);

        final after = subject.day.shown.firstWhere(
          (item) => item.reservation.id == 'upcoming-15',
        );
        expect(after.status, ReservationDisplayStatus.visited);
        expect(after.canCancel, isFalse);
      });
    });

    test('日が変わると、今日の印を次の日に移し、選んでいる日はそのまま', () {
      fakeAsync((async) {
        final subject = _Subject(
          now: DateTime.parse('2026-11-12T23:00:00+09:00'),
        );
        _settle(async);
        expect(subject.state.today, _today);

        subject.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
        async
          ..elapse(const Duration(hours: 1))
          ..elapse(Duration.zero);

        expect(subject.state.today, const JstDate(2026, 11, 13));
        expect(subject.state.selectedDate, _today);
      });
    });

    test('refresh で、いまの時刻で求め直す（アプリが前面に戻ったとき）', () async {
      final subject = _Subject();
      await subject.settle();

      subject.clock.current = DateTime.parse('2026-11-12T16:00:00+09:00');
      subject.viewModel.refresh();
      await subject.settle();

      final item = subject.day.shown.firstWhere(
        (item) => item.reservation.id == 'upcoming-15',
      );
      expect(item.status, ReservationDisplayStatus.visited);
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

/// キャンセルの操作（#202 要件 14・15、要件 46・47・59・60）。
void _cancelTests() {
  group('キャンセル', () {
    Reservation upcoming15(_Subject subject) => subject.day.shown
        .firstWhere((item) => item.reservation.id == 'upcoming-15')
        .reservation;

    test('キャンセルできたら成功を返し、スタッフのキャンセルとして書き込む', () async {
      final subject = _Subject();
      await subject.settle();

      final result = await subject.viewModel.cancel(upcoming15(subject));
      await subject.settle();

      expect(result, isA<StaffReservationsCancelSucceeded>());
      expect(subject.reservations.cancelCalls, [
        (reservationId: 'upcoming-15', cancelledBy: CancelledBy.staff),
      ]);
      expect(subject.state.cancellingId, isNull);
      final item = subject.day.shown.firstWhere(
        (item) => item.reservation.id == 'upcoming-15',
      );
      expect(item.status, ReservationDisplayStatus.cancelled);
    });

    test('書き込みに失敗したら、エラーを持つ失敗を返す', () async {
      final subject = _Subject();
      await subject.settle();
      final error = WriteNetworkException(Exception('offline'));
      subject.reservations.nextCancelError = error;

      final result = await subject.viewModel.cancel(upcoming15(subject));

      expect(result, StaffReservationsCancelFailed(error));
      expect(subject.state.cancellingId, isNull);
    });

    test('確認の間に開始時刻を過ぎていたら、何も書かずに null を返し、キャンセルできなくする', () async {
      final subject = _Subject();
      await subject.settle();
      final reservation = upcoming15(subject);

      subject.clock.current = DateTime.parse('2026-11-12T15:00:00+09:00');
      final result = await subject.viewModel.cancel(reservation);
      await subject.settle();

      expect(result, isNull);
      expect(subject.reservations.cancelCalls, isEmpty);
      final item = subject.day.shown.firstWhere(
        (item) => item.reservation.id == 'upcoming-15',
      );
      expect(item.canCancel, isFalse);
    });

    test('処理中は、処理中の予約の ID を出し、二度呼んでも書き込みは 1 回', () async {
      final subject = _Subject();
      await subject.settle();
      final gate = Completer<void>();
      subject.reservations.cancelGate = gate;

      final first = subject.viewModel.cancel(upcoming15(subject));
      await subject.settle();
      expect(subject.state.cancellingId, 'upcoming-15');

      final second = await subject.viewModel.cancel(
        subject.day.shown
            .firstWhere((item) => item.reservation.id == 'upcoming-18')
            .reservation,
      );
      expect(second, isNull);

      gate.complete();
      expect(await first, isA<StaffReservationsCancelSucceeded>());
      expect(subject.reservations.cancelCalls, hasLength(1));
    });

    test('処理中にデータが更新されても、処理中のまま', () async {
      final subject = _Subject();
      await subject.settle();
      final gate = Completer<void>();
      subject.reservations.cancelGate = gate;

      final pending = subject.viewModel.cancel(upcoming15(subject));
      await subject.settle();
      subject.reservations.publish();
      await subject.settle();

      expect(subject.state.cancellingId, 'upcoming-15');

      gate.complete();
      await pending;
    });

    test('処理中に画面を閉じても、書き込みを続けて結果を返す', () async {
      final subject = _Subject();
      await subject.settle();
      final gate = Completer<void>();
      subject.reservations.cancelGate = gate;

      final pending = subject.viewModel.cancel(upcoming15(subject));
      await subject.settle();
      subject.subscription.close();
      await subject.settle();
      gate.complete();

      expect(await pending, isA<StaffReservationsCancelSucceeded>());
      expect(subject.reservations.cancelCalls, hasLength(1));
    });

    test('認証の失効のあとのログアウトは、画面を閉じたあとも動き、失敗は記録して投げる', () async {
      final subject = _Subject();
      await subject.settle();
      final viewModel = subject.viewModel;
      subject.subscription.close();
      await subject.settle();

      await viewModel.signOutAfterSessionExpired();
      expect(subject.auth.calls, contains('signOut'));

      subject.auth.signOutError = const AuthNetworkException();
      await expectLater(
        viewModel.signOutAfterSessionExpired(),
        throwsA(isA<AuthNetworkException>()),
      );
      expect(subject.logger.errors, ['認証の失効のあと、ログアウトできませんでした']);
    });
  });
}
