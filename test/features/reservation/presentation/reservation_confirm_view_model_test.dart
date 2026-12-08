// 内容の確認の ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、偽物のリポジトリと固定の時計で、表示する値と操作を確かめる。
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/reservation/domain/reservation_rejection.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_view_model.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fake_profile_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/fixed_clock.dart';
import '../../../support/recording_logger.dart';

const _customer = AuthUser(
  uid: 'c1',
  isAnonymous: true,
  displayName: 'ゲスト-A1B2',
);

const _profile = CustomerProfile(
  memberNumber: 7,
  fields: ProfileFields(lastName: '山田', firstName: '花子'),
);

/// 日本時間 2026-11-12（木）9:00。
final DateTime _now = DateTime.parse('2026-11-12T09:00:00+09:00');

/// 日本時間 2026-11-13（金）10:00（予約できる日時）。
final DateTime _friday10 = DateTime.parse('2026-11-13T10:00:00+09:00');

/// 日本時間 2026-11-13（金）11:00（予約できる日時）。
final DateTime _friday11 = DateTime.parse('2026-11-13T11:00:00+09:00');

final Menu _menu = seedMenus.first;

/// ViewModel を動かす準備。
class _Subject {
  _Subject({FakeStoreSettingsRepository? storeSettings, DateTime? startAt})
    : storeSettings = storeSettings ?? FakeStoreSettingsRepository() {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(
          auth: auth,
          profiles: profiles,
          reservations: reservations,
          storeSettings: this.storeSettings,
        ),
        clockProvider.overrideWithValue(FixedClock(_now)),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
    select(_menu, startAt ?? _friday10);
    // 画面を開く。画面が開いている間と同じく、購読を続ける（自動で破棄されないように）。
    subscription = container.listen(
      reservationConfirmViewModelProvider,
      (_, next) => states.add(next),
    );
  }

  final auth = FakeAuthRepository(signedInUser: _customer);
  final profiles = FakeProfileRepository(profiles: {'c1': _profile});
  final reservations = FakeReservationRepository();
  final FakeStoreSettingsRepository storeSettings;
  final logger = RecordingLogger();
  late final ProviderContainer container;
  late final ProviderSubscription<ReservationConfirmUiState?> subscription;

  /// 届いた表示する値（届いた順）。
  final states = <ReservationConfirmUiState?>[];

  ReservationConfirmUiState get state =>
      container.read(reservationConfirmViewModelProvider)!;

  ReservationConfirmViewModel get viewModel =>
      container.read(reservationConfirmViewModelProvider.notifier);

  ReservationDraft get draft => container.read(reservationFlowProvider);

  /// 予約の流れで、メニューと日時を選ぶ。
  void select(Menu menu, DateTime startAt) {
    container.read(reservationFlowProvider.notifier)
      ..selectMenu(menu)
      ..selectStartAt(startAt);
  }

  /// ログイン状態・プロフィール・予約の決まりが届くまで待つ。
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

void main() {
  group('表示する値', () {
    test('日時まで選んでいないときは、null', () {
      final container = ProviderContainer.test(
        overrides: [
          ...fakeRepositoryOverrides(),
          clockProvider.overrideWithValue(FixedClock(_now)),
        ],
      );
      container.read(reservationFlowProvider.notifier).selectMenu(_menu);

      expect(container.read(reservationConfirmViewModelProvider), isNull);
    });

    test('選んだメニューと日時・お名前・キャンセルできる最後の分を出す', () async {
      final subject = _Subject();
      await subject.settle();

      final state = subject.state;
      expect(state.menu, _menu);
      expect(state.startAt, _friday10);
      expect(state.showsYear, isFalse);
      expect(state.customerName, '山田　花子');
      // 既定のキャンセル受付期限は前日 24 時（当日 0:00）なので、前日の 23:59。
      expect(
        state.cancelLastMinute.value,
        DateTime.parse('2026-11-12T23:59:00+09:00'),
      );
      expect(state.confirming, isFalse);
      expect(state.result, isNull);
    });

    test('年をまたぐ予約は、日時に年を付ける', () async {
      final subject = _Subject(
        startAt: DateTime.parse('2027-01-05T10:00:00+09:00'),
      );
      await subject.settle();

      expect(subject.state.showsYear, isTrue);
    });

    test('プロフィールを読めるまでは、お名前は null（確定させない）', () {
      final subject = _Subject();

      expect(subject.state.customerName, isNull);
    });

    test('予約の決まりを読み込んでいる間は、キャンセルできる最後の分は読み込み中', () async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.bookingRules.hold = true;
      final subject = _Subject(storeSettings: storeSettings);
      await subject.settle();

      expect(subject.state.cancelLastMinute.isLoading, isTrue);
    });

    test('予約の決まりを読めないときは、キャンセルできる最後の分は失敗。再試行で読み直す', () async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.bookingRules.error = Exception('unavailable');
      final subject = _Subject(storeSettings: storeSettings);
      await subject.settle();
      expect(subject.state.cancelLastMinute.hasError, isTrue);

      storeSettings.bookingRules.error = null;
      subject.viewModel.retryBookingRules();
      await subject.settle();

      expect(subject.state.cancelLastMinute.hasValue, isTrue);
      expect(subject.state.cancelLastMinute.hasError, isFalse);
    });
  });

  group('予約を確定する', () {
    // 書き込みを待たせずに、すぐ終わらせる。確定の状態（ReservationConfirmation）の
    // 処理中は、ViewModel が求め直す前に終わるので、ViewModel が自分で処理中を
    // 持っていないと、画面に処理中が届かず、結果も出せない（PR #228）。
    test('書き込みがすぐ終わっても、処理中になったことと、終わって結果が出たことが、'
        '購読している画面に届く。そのあと予約の決まりが更新されても、処理中には戻らない', () async {
      final subject = _Subject();
      await subject.settle();
      subject.states.clear();
      subject.reservations.nextCreateError = const WriteNetworkException();

      await subject.viewModel.confirm();
      await subject.settle();
      subject.storeSettings.bookingRules.emit(
        const BookingRules(customerCancelDeadlineHour: 18),
      );
      await subject.settle();

      final states = subject.states.nonNulls.toList();
      expect(states.first.confirming, isTrue);
      expect(states.first.result, isNull);
      expect(states[1].confirming, isFalse);
      expect(
        states[1].result,
        const ReservationConfirmResult.failed(WriteNetworkException()),
      );
      // 処理中から処理中でなくなったのは、1 回だけ（画面は、そのときだけ結果を出す）。
      var finished = 0;
      for (var i = 1; i < states.length; i++) {
        if (states[i - 1].confirming && !states[i].confirming) finished++;
      }
      expect(finished, 1);
    });

    test('成功すると、成功を返し、予約の流れを完了にする', () async {
      final subject = _Subject();
      await subject.settle();

      final result = await subject.viewModel.confirm();
      await subject.settle();

      expect(result, const ReservationConfirmResult.succeeded());
      expect(subject.reservations.createCalls, 1);
      expect(subject.draft.completed, isTrue);
      expect(subject.state.confirming, isFalse);
      expect(subject.state.result, const ReservationConfirmResult.succeeded());
    });

    test('枠の競合は、枠の競合を返す', () async {
      final subject = _Subject();
      await subject.settle();
      subject.reservations.nextCreateError = const WriteConflictException();

      final result = await subject.viewModel.confirm();
      await subject.settle();

      expect(result, const ReservationConfirmResult.slotTaken());
      expect(subject.state.result, const ReservationConfirmResult.slotTaken());
      expect(subject.draft.completed, isFalse);
    });

    test('予約の決まりに外れたときは、その理由を返す（書き込まない）', () async {
      // 当日予約を受け付けないので、今日の予約枠は予約できる期間の外。
      final subject = _Subject(
        startAt: DateTime.parse('2026-11-12T15:00:00+09:00'),
      );
      await subject.settle();

      final result = await subject.viewModel.confirm();

      expect(result, isA<ReservationConfirmRejected>());
      expect(
        (result! as ReservationConfirmRejected).rejection,
        isA<OutsideBookingPeriodRejection>(),
      );
      expect(subject.reservations.createCalls, 0);
    });

    test('ログインが無効になっていたときは、ログインが無効を返す', () async {
      final subject = _Subject();
      await subject.settle();
      subject.reservations.nextCreateError =
          const WriteSessionExpiredException();

      final result = await subject.viewModel.confirm();

      expect(result, isA<ReservationConfirmSessionExpired>());
    });

    test('書き込みに失敗したときは、失敗を返し、記録する', () async {
      final subject = _Subject();
      await subject.settle();
      const error = WriteNetworkException();
      subject.reservations.nextCreateError = error;

      final result = await subject.viewModel.confirm();
      await subject.settle();

      expect(result, const ReservationConfirmResult.failed(error));
      expect(
        subject.state.result,
        const ReservationConfirmResult.failed(error),
      );
      expect(subject.logger.errors, isNotEmpty);
    });

    // 完了のあとに、ブラウザの「戻る」で内容の確認に戻れることがある（#233）。そこで
    // 押しても、処理中にしない（処理中から処理中でなくなると、画面がもう一度完了に
    // 移してしまう。#243）。
    test('完了のあとは、何もしない（表示する値は変わらず、書き込みは 1 回）', () async {
      final subject = _Subject();
      await subject.settle();
      await subject.viewModel.confirm();
      await subject.settle();
      subject.states.clear();

      expect(await subject.viewModel.confirm(), isNull);
      await subject.settle();

      expect(subject.states, isEmpty);
      expect(subject.state.confirming, isFalse);
      expect(subject.reservations.createCalls, 1);
    });

    test('処理中は確定中で、二度目は何もしない（書き込みは 1 回）', () async {
      final subject = _Subject();
      await subject.settle();
      subject.reservations.createGate = Completer<void>();

      final first = subject.viewModel.confirm();
      await subject.settle();
      expect(subject.state.confirming, isTrue);

      expect(await subject.viewModel.confirm(), isNull);

      subject.reservations.createGate!.complete();
      expect(await first, const ReservationConfirmResult.succeeded());
      expect(subject.reservations.createCalls, 1);
    });

    test('処理中に予約の決まりが更新されても、確定中のまま', () async {
      final subject = _Subject();
      await subject.settle();
      subject.reservations.createGate = Completer<void>();

      final first = subject.viewModel.confirm();
      await subject.settle();
      subject.storeSettings.bookingRules.emit(
        const BookingRules(customerCancelDeadlineHour: 18),
      );
      await subject.settle();

      expect(
        subject.state.cancelLastMinute.value,
        DateTime.parse('2026-11-12T17:59:00+09:00'),
      );
      expect(subject.state.confirming, isTrue);

      subject.reservations.createGate!.complete();
      await first;
    });

    test('処理中に選び直したら、前の流れの結果は、選び直した内容に届かない', () async {
      final subject = _Subject();
      await subject.settle();
      subject.reservations.createGate = Completer<void>();
      subject.reservations.nextCreateError = const WriteNetworkException();

      final first = subject.viewModel.confirm();
      await subject.settle();
      // 「予約する」タブで流れをやり直して、別の日時を選んだ。
      subject.select(_menu, _friday11);
      await subject.settle();
      expect(subject.state.startAt, _friday11);
      expect(subject.state.confirming, isFalse);

      subject.reservations.createGate!.complete();
      await first;
      await subject.settle();

      expect(subject.state.confirming, isFalse);
      expect(subject.state.result, isNull);
      // 選び直した内容の表示する値には、前の流れの失敗が一度も届いていない。
      for (final state in subject.states.nonNulls) {
        if (state.startAt == _friday11) expect(state.result, isNull);
      }
    });

    test('処理中に画面を離れても（ViewModel が破棄されても）、確定を続け、流れを完了にする', () async {
      final subject = _Subject();
      await subject.settle();
      subject.reservations.createGate = Completer<void>();

      final result = subject.viewModel.confirm();
      await subject.settle();
      subject.subscription.close();
      await subject.settle();
      expect(
        subject.container.exists(reservationConfirmViewModelProvider),
        isFalse,
      );

      subject.reservations.createGate!.complete();

      expect(await result, const ReservationConfirmResult.succeeded());
      expect(subject.draft.completed, isTrue);
    });
  });

  group('認証の失効のあとのログアウト', () {
    test('ログアウトする', () async {
      final subject = _Subject();
      await subject.settle();

      await subject.viewModel.signOutAfterSessionExpired();

      expect(subject.auth.calls, contains('signOut'));
    });

    test('ログアウトに失敗したら、記録して投げる', () async {
      final subject = _Subject();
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
