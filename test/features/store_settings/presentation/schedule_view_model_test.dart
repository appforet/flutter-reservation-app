// 営業時間・予約枠の ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、偽物のリポジトリと固定の時計で、表示する値と操作を確かめる。
// 開いたまま日付が変わるときは、固定の時計の時刻を進め、タイマーは fake_async で進める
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
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_view_model.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/fixed_clock.dart';
import '../../../support/recording_logger.dart';

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

// 既定の今は、日本時間 2026-11-12（木）9:00（defaultTestNow）。
const _today = JstDate(2026, 11, 12);
const _nov13 = JstDate(2026, 11, 13); // 金曜
const _nov25 = JstDate(2026, 11, 25);
const int _friday = DateTime.friday;

/// 金曜（11/13）10:00 の予約済みの予約。
List<Reservation> _fridayReservation() => [
  Reservation(
    id: 'fri-10',
    menuName: '全身整体',
    durationMinutes: 60,
    priceYen: 6000,
    startAt: _nov13.at(const JstTime(10, 0)),
    status: ReservationStatus.booked,
  ),
];

/// 金曜を定休日にする営業時間（金曜の予約にかかる）。
BusinessHours _fridayClosed() =>
    seedBusinessHours.withDay(_friday, DayHours.defaultClosed);

/// 確認を出さない（予約がないので呼ばれない）。呼ばれたら失敗にする。
Future<bool> _neverConfirm(int count) => throw StateError('予約がないので、確認は出ないはず');

/// ViewModel を動かす準備。fake_async で動かすときは、`fakeAsync` の中で作る
/// （外で作ると、タイマーが fake_async の時計で進まない）。
class _Subject {
  _Subject({
    FakeStoreSettingsRepository? storeSettings,
    FakeReservationRepository? reservations,
    DateTime? now,
  }) : storeSettings = storeSettings ?? FakeStoreSettingsRepository(),
       reservations = reservations ?? FakeReservationRepository(),
       clock = FixedClock(now ?? defaultTestNow) {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(
          auth: auth,
          storeSettings: this.storeSettings,
          reservations: this.reservations,
        ),
        clockProvider.overrideWithValue(clock),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
    // 画面を開く。画面が開いている間と同じく、購読を続ける（自動で破棄されないように）。
    subscription = container.listen(provider, (_, _) {});
  }

  final auth = FakeAuthRepository(signedInUser: _staff);
  final FakeStoreSettingsRepository storeSettings;
  final FakeReservationRepository reservations;
  final FixedClock clock;
  final logger = RecordingLogger();
  late final ProviderContainer container;
  late final ProviderSubscription<ScheduleUiState> subscription;

  /// この ViewModel の画面（開いた画面ごとに別の値を渡す。#271）。
  final ScheduleViewModelProvider provider = scheduleViewModelProvider(
    Object(),
  );

  ScheduleUiState get state => container.read(provider);

  ScheduleViewModel get viewModel => container.read(provider.notifier);

  /// 金曜を定休日に編集して、営業時間を保存する。
  Future<ScheduleWriteResult?> saveFridayClosed({
    required ConfirmSettingsImpact confirm,
  }) {
    viewModel.editDay(_friday, DayHours.defaultClosed);
    return viewModel.saveBusinessHours(confirm: confirm);
  }

  /// 設定が届くまで待つ。
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

/// fake_async の中で、設定が届くまで進める。
void _settle(FakeAsync async) {
  for (var i = 0; i < 10; i++) {
    async.elapse(Duration.zero);
  }
}

void main() {
  group('表示する値', () {
    test('届くまでは、3 つの部分とも読み込み中', () {
      final subject = _Subject();

      expect(subject.state.businessHours.isLoading, isTrue);
      expect(subject.state.bookingRules.isLoading, isTrue);
      expect(subject.state.closedDates.isLoading, isTrue);
      expect(subject.state.today, _today);
    });

    test('届いたら、営業時間・予約の決まり・今日以降の休業日を出す', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(
          rules: BookingRules.defaults.copyWith(bookingDaysAhead: 60),
          closedDates: {_today.addDays(-1), _nov25, _today},
        ),
      );
      await subject.settle();

      expect(subject.state.businessHours.requireValue, seedBusinessHours);
      expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 60);
      // 昨日は出さない。日付の順に並べる。
      expect(subject.state.closedDates.requireValue, [_today, _nov25]);
      expect(subject.state.savingBusinessHours, isFalse);
      expect(subject.state.savingClosedDays, isFalse);
      expect(subject.state.savingBookingRules, isFalse);
    });

    test('休業日がないときは、空の一覧', () async {
      final subject = _Subject();
      await subject.settle();

      expect(subject.state.closedDates.requireValue, isEmpty);
    });

    test('部分ごとに失敗にし、それぞれの再試行で読み直す', () async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25});
      storeSettings.businessHours.error = Exception('unavailable');
      storeSettings.bookingRules.error = Exception('unavailable');
      storeSettings.closed.error = Exception('unavailable');
      final subject = _Subject(storeSettings: storeSettings);
      await subject.settle();

      expect(subject.state.businessHours.hasError, isTrue);
      expect(subject.state.bookingRules.hasError, isTrue);
      expect(subject.state.closedDates.hasError, isTrue);

      storeSettings.businessHours.error = null;
      subject.viewModel.retryBusinessHours();
      await subject.settle();
      expect(subject.state.businessHours.requireValue, seedBusinessHours);
      expect(subject.state.bookingRules.hasError, isTrue);
      expect(subject.state.closedDates.hasError, isTrue);

      storeSettings.bookingRules.error = null;
      subject.viewModel.retryBookingRules();
      await subject.settle();
      expect(subject.state.bookingRules.requireValue, BookingRules.defaults);
      expect(subject.state.closedDates.hasError, isTrue);

      storeSettings.closed.error = null;
      subject.viewModel.retryClosedDates();
      await subject.settle();
      expect(subject.state.closedDates.requireValue, [_nov25]);
    });

    test('開いたまま日本時間の日付が変わったら、「今日」を求め直し、過ぎた日を一覧から外す', () {
      fakeAsync((async) {
        // 日本時間 11-12 23:50。
        final subject = _Subject(
          storeSettings: FakeStoreSettingsRepository(
            closedDates: {_today, _nov25},
          ),
          now: DateTime.utc(2026, 11, 12, 14, 50),
        );
        _settle(async);
        expect(subject.state.today, _today);
        expect(subject.state.closedDates.requireValue, [_today, _nov25]);

        // 日本時間 11-13 0:00。
        subject.clock.current = DateTime.utc(2026, 11, 12, 15);
        async.elapse(const Duration(minutes: 10));
        _settle(async);

        expect(subject.state.today, _nov13);
        expect(subject.state.closedDates.requireValue, [_nov25]);
      });
    });

    group('前面に戻ったとき（refreshIfDayChanged、#274）', () {
      test('日付が変わっていたら、タイマーを待たずに「今日」を求め直す。編集している営業時間は消さない', () {
        fakeAsync((async) {
          // 日本時間 11-12 23:50。
          final subject = _Subject(
            storeSettings: FakeStoreSettingsRepository(
              closedDates: {_today, _nov25},
            ),
            now: DateTime.utc(2026, 11, 12, 14, 50),
          );
          _settle(async);
          subject.viewModel.editDay(_friday, DayHours.defaultClosed);
          final draft = subject.state.businessHoursDraft;

          // スリープ中にタイマーが進まず、日本時間 11-13 0:30 になっていた。
          subject.clock.current = DateTime.utc(2026, 11, 12, 15, 30);
          subject.viewModel.refreshIfDayChanged();
          _settle(async);

          expect(subject.state.today, _nov13);
          expect(subject.state.closedDates.requireValue, [_nov25]);
          expect(subject.state.businessHoursDraft, draft);
          expect(
            async.pendingTimers
                .where((timer) => timer.duration > Duration.zero)
                .single
                .duration,
            const Duration(hours: 23, minutes: 30),
          );
        });
      });

      test('日付が変わっていなければ、表示はそのままで、タイマーだけを今の時刻で仕掛け直す', () {
        fakeAsync((async) {
          // 日本時間 11-12 20:00。
          final storeSettings = FakeStoreSettingsRepository(
            closedDates: {_today, _nov25},
          );
          final subject = _Subject(
            storeSettings: storeSettings,
            now: DateTime.utc(2026, 11, 12, 11),
          );
          _settle(async);
          subject.viewModel.editDay(_friday, DayHours.defaultClosed);
          final before = subject.state;
          // 新しい購読を始めていれば、休業日はまだ届かない（読み込み中になる）。
          storeSettings.closed.hold = true;

          // スリープ中にタイマーが進まず、同じ日の 23:00 になっていた。
          subject.clock.current = DateTime.utc(2026, 11, 12, 14);
          subject.viewModel.refreshIfDayChanged();
          _settle(async);

          expect(subject.state, before);
          expect(
            async.pendingTimers
                .where((timer) => timer.duration > Duration.zero)
                .single
                .duration,
            const Duration(hours: 1),
          );
        });
      });
    });

    test('画面を閉じたら、日付が変わるときのタイマーを残さない', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);
        expect(
          async.pendingTimers.where((timer) => timer.duration > Duration.zero),
          isNotEmpty,
        );

        subject.subscription.close();
        _settle(async);

        expect(
          async.pendingTimers.where((timer) => timer.duration > Duration.zero),
          isEmpty,
        );
      });
    });
  });

  group('営業時間の編集', () {
    test('開いた画面ごとに、別の編集の値を持つ（閉じている途中に、もう一度開いたとき。#271）', () async {
      final subject = _Subject();
      await subject.settle();
      final saved = subject.state.businessHoursDraft;
      subject.viewModel.editDay(_friday, DayHours.defaultClosed);

      // 前の画面が閉じきる前に、もう一度開いた。
      final provider = scheduleViewModelProvider(Object());
      subject.container.listen(provider, (_, _) {});
      await subject.settle();

      expect(subject.container.read(provider).businessHoursDraft, saved);
      expect(
        subject.state.businessHoursDraft?.byWeekday[_friday],
        DayHours.defaultClosed,
      );
    });

    test('届くまでは、編集の値はなく、保存できない。保存しても何もしない', () async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.businessHours.hold = true;
      final subject = _Subject(storeSettings: storeSettings);
      await subject.settle();

      expect(subject.state.businessHoursDraft, isNull);
      expect(subject.state.canSaveBusinessHours, isFalse);
      expect(
        await subject.viewModel.saveBusinessHours(confirm: _neverConfirm),
        isNull,
      );
      expect(storeSettings.writes, isEmpty);
    });

    test('届いた営業時間を、決まっていない曜日を定休日で埋めて編集の元にする', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(
          hours: BusinessHours.allClosed,
        ),
      );
      await subject.settle();

      expect(
        subject.state.businessHoursDraft,
        BusinessHours.editable(BusinessHours.allClosed),
      );
      expect(subject.state.canSaveBusinessHours, isTrue);
    });

    test('曜日の欄を変えると、編集の値と保存できるかが変わる', () async {
      final subject = _Subject();
      await subject.settle();

      subject.viewModel.editDay(_friday, DayHours.defaultClosed);
      expect(
        subject.state.businessHoursDraft?.byWeekday[_friday],
        DayHours.defaultClosed,
      );
      expect(subject.state.canSaveBusinessHours, isTrue);

      subject.viewModel.editDay(
        _friday,
        const DayHours(
          isOpen: true,
          openTime: JstTime(18, 0),
          closeTime: JstTime(10, 0),
        ),
      );
      expect(subject.state.canSaveBusinessHours, isFalse);
    });

    test('編集していなければ、ほかの端末で変わった営業時間をそのまま出す', () async {
      final subject = _Subject();
      await subject.settle();

      subject.storeSettings.businessHours.emit(_fridayClosed());
      await subject.settle();

      expect(subject.state.businessHoursDraft, _fridayClosed());
    });

    test('編集の途中なら、ほかの端末で変わった営業時間が届いても、入力した内容を消さない', () async {
      final subject = _Subject();
      await subject.settle();
      const edited = DayHours(
        isOpen: true,
        openTime: JstTime(11, 0),
        closeTime: JstTime(19, 0),
      );
      subject.viewModel.editDay(DateTime.monday, edited);

      subject.storeSettings.businessHours.emit(_fridayClosed());
      await subject.settle();

      expect(subject.state.businessHours.requireValue, _fridayClosed());
      expect(
        subject.state.businessHoursDraft?.byWeekday[DateTime.monday],
        edited,
      );
      expect(
        subject.state.businessHoursDraft?.byWeekday[_friday],
        seedBusinessHours.byWeekday[_friday],
      );
    });

    test('確認で「戻る」なら、編集している内容をそのまま残す', () async {
      final subject = _Subject(
        reservations: FakeReservationRepository(
          reservations: _fridayReservation(),
        ),
      );
      await subject.settle();

      final result = await subject.saveFridayClosed(
        confirm: (count) async => false,
      );

      expect(result, isA<ScheduleWriteDeclined>());
      expect(subject.state.businessHoursDraft, _fridayClosed());
      expect(subject.storeSettings.writes, isEmpty);
    });
  });

  group('休業日の追加', () {
    test('「今日」は追加する時点の時計で決める（0 時をまたいだら、前日は追加しない）', () async {
      // 日本時間 11-12 23:50。
      final subject = _Subject(now: DateTime.utc(2026, 11, 12, 14, 50));
      await subject.settle();
      // 日本時間 11-12 23:50 の時点で、画面の「今日」を読んでおく。
      expect(subject.state.today, _today);

      // 日本時間 11-13 0:10。
      subject.clock.current = DateTime.utc(2026, 11, 12, 15, 10);
      final result = await subject.viewModel.addClosedDate(
        _today,
        confirm: _neverConfirm,
      );

      expect(result, isNull);
      expect(subject.storeSettings.writes, isEmpty);
    });

    test('日付の選択で選べる最初の日は、押した時点の時計の今日', () async {
      final subject = _Subject(now: DateTime.utc(2026, 11, 12, 14, 50));
      await subject.settle();

      expect(subject.viewModel.closedDayFirstSelectable(), _today);
      subject.clock.current = DateTime.utc(2026, 11, 12, 15, 10);
      expect(subject.viewModel.closedDayFirstSelectable(), _nov13);
    });

    test('過去の日付（昨日）は追加しない。今日は追加する', () async {
      final subject = _Subject();
      await subject.settle();

      final past = await subject.viewModel.addClosedDate(
        _today.addDays(-1),
        confirm: _neverConfirm,
      );
      expect(past, isNull);
      expect(subject.storeSettings.writes, isEmpty);

      final added = await subject.viewModel.addClosedDate(
        _today,
        confirm: _neverConfirm,
      );
      expect(added, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['addClosedDate:2026-11-12']);
    });

    test('予約にかかるときは、件数で確かめ、「戻る」なら書き込まない', () async {
      final subject = _Subject(
        reservations: FakeReservationRepository(
          reservations: _fridayReservation(),
        ),
      );
      await subject.settle();
      final counts = <int>[];

      final result = await subject.viewModel.addClosedDate(
        _nov13,
        confirm: (count) async {
          counts.add(count);
          // 確認を出している間は、処理中にしない。
          expect(subject.state.savingClosedDays, isFalse);
          return false;
        },
      );

      expect(counts, [1]);
      expect(result, isA<ScheduleWriteDeclined>());
      expect(subject.storeSettings.writes, isEmpty);
    });

    test('確認を出している間の二度目は、何もしない', () async {
      final subject = _Subject(
        reservations: FakeReservationRepository(
          reservations: _fridayReservation(),
        ),
      );
      await subject.settle();
      final confirming = Completer<bool>();

      final first = subject.viewModel.addClosedDate(
        _nov13,
        confirm: (_) => confirming.future,
      );
      await subject.settle();
      final second = await subject.viewModel.addClosedDate(
        _nov25,
        confirm: _neverConfirm,
      );
      expect(second, isNull);
      expect(await subject.viewModel.removeClosedDate(_nov25), isNull);

      confirming.complete(true);
      expect(await first, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['addClosedDate:2026-11-13']);
    });

    test('予約の数え上げに失敗したら、書き込まずに失敗を返す', () async {
      final reservations = FakeReservationRepository(
        reservations: _fridayReservation(),
      )..nextFetchBookedError = const WriteNetworkException();
      final subject = _Subject(reservations: reservations);
      await subject.settle();

      final result = await subject.viewModel.addClosedDate(
        _nov13,
        confirm: _neverConfirm,
      );

      expect(result, isA<ScheduleWriteFailed>());
      expect(subject.storeSettings.writes, isEmpty);
      expect(subject.state.savingClosedDays, isFalse);
    });
    test('書き込みの処理中の二度目（追加・削除）は、何もしない。書き込みは 1 回', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(closedDates: {_nov25}),
      );
      await subject.settle();
      final gate = subject.storeSettings.writeGate = Completer<void>();

      final first = subject.viewModel.addClosedDate(
        _nov13,
        confirm: _neverConfirm,
      );
      await subject.settle();
      expect(subject.state.savingClosedDays, isTrue);
      expect(
        await subject.viewModel.addClosedDate(_nov13, confirm: _neverConfirm),
        isNull,
      );
      expect(await subject.viewModel.removeClosedDate(_nov25), isNull);

      gate.complete();
      expect(await first, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['addClosedDate:2026-11-13']);
      expect(subject.state.savingClosedDays, isFalse);
    });
  });

  group('休業日の削除', () {
    test('確認を出さずに外す。書き込みの失敗は失敗を返し、記録する', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(closedDates: {_nov25}),
      );
      await subject.settle();

      subject.storeSettings.nextWriteError = const WriteNetworkException();
      final failed = await subject.viewModel.removeClosedDate(_nov25);
      expect(failed, isA<ScheduleWriteFailed>());
      expect(subject.logger.errors, ['休業日を削除できませんでした']);

      final removed = await subject.viewModel.removeClosedDate(_nov25);
      expect(removed, isA<ScheduleWriteSucceeded>());
      await subject.settle();
      expect(subject.state.closedDates.requireValue, isEmpty);
    });
  });

  group('営業時間の保存', () {
    test('保存できない内容は、何もしない', () async {
      final subject = _Subject();
      await subject.settle();
      final invalid = seedBusinessHours.withDay(
        _friday,
        const DayHours(
          isOpen: true,
          openTime: JstTime(18, 0),
          closeTime: JstTime(10, 0),
        ),
      );
      expect(invalid.canSave, isFalse);
      subject.viewModel.editDay(_friday, invalid.byWeekday[_friday]!);
      expect(subject.state.canSaveBusinessHours, isFalse);

      expect(
        await subject.viewModel.saveBusinessHours(confirm: _neverConfirm),
        isNull,
      );
      expect(subject.storeSettings.writes, isEmpty);
    });

    test('予約にかからなければ、確かめずに保存する', () async {
      final subject = _Subject();
      await subject.settle();

      final result = await subject.saveFridayClosed(confirm: _neverConfirm);

      expect(result, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['saveBusinessHours']);
    });

    test('確認が例外を投げたら保存せず、処理中のまま止まらない。もう一度保存できる', () async {
      final subject = _Subject(
        reservations: FakeReservationRepository(
          reservations: _fridayReservation(),
        ),
      );
      await subject.settle();

      final declined = await subject.saveFridayClosed(
        confirm: (count) => throw StateError('ダイアログを出せなかった'),
      );

      expect(declined, isA<ScheduleWriteDeclined>());
      expect(subject.storeSettings.writes, isEmpty);
      expect(subject.state.savingBusinessHours, isFalse);
      expect(subject.logger.errors, ['設定の変更の確認を出せませんでした']);

      final saved = await subject.saveFridayClosed(
        confirm: (count) async => true,
      );
      expect(saved, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['saveBusinessHours']);
    });

    test('確認を出している間の二度目は、何もしない', () async {
      final subject = _Subject(
        reservations: FakeReservationRepository(
          reservations: _fridayReservation(),
        ),
      );
      await subject.settle();
      final confirming = Completer<bool>();

      final first = subject.saveFridayClosed(confirm: (_) => confirming.future);
      await subject.settle();
      // 確認を出している間は、処理中にしない（進行表示を出さない）。
      expect(subject.state.savingBusinessHours, isFalse);
      expect(
        await subject.saveFridayClosed(confirm: _neverConfirm),
        isNull,
      );

      confirming.complete(true);
      expect(await first, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['saveBusinessHours']);
    });

    test('書き込みの失敗は、失敗を返して記録する', () async {
      final subject = _Subject();
      await subject.settle();
      subject.storeSettings.nextWriteError = const WriteNetworkException();

      final result = await subject.saveFridayClosed(confirm: _neverConfirm);

      expect(result, isA<ScheduleWriteFailed>());
      expect(subject.logger.errors, ['営業時間を保存できませんでした']);
      expect(subject.state.savingBusinessHours, isFalse);
    });

    test('処理中の二度呼びでは、書き込みは 1 回。処理中にデータが更新されても、処理中のまま', () async {
      final subject = _Subject();
      await subject.settle();
      final gate = subject.storeSettings.writeGate = Completer<void>();

      final first = subject.saveFridayClosed(confirm: _neverConfirm);
      await subject.settle();
      expect(subject.state.savingBusinessHours, isTrue);

      final second = await subject.saveFridayClosed(confirm: _neverConfirm);
      expect(second, isNull);

      // 処理中に、ほかの端末で予約の決まりが変わる（build が走り直す）。
      subject.storeSettings.bookingRules.emit(
        BookingRules.defaults.copyWith(bookingDaysAhead: 90),
      );
      await subject.settle();
      expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 90);
      expect(subject.state.savingBusinessHours, isTrue);

      gate.complete();
      expect(await first, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['saveBusinessHours']);
      expect(subject.state.savingBusinessHours, isFalse);
    });
    test('処理中に日本時間の日付が変わっても、処理中のまま。二度目は何もしない', () {
      fakeAsync((async) {
        // 日本時間 11-12 23:50。
        final subject = _Subject(now: DateTime.utc(2026, 11, 12, 14, 50));
        _settle(async);
        final gate = subject.storeSettings.writeGate = Completer<void>();

        ScheduleWriteResult? first;
        unawaited(
          subject
              .saveFridayClosed(confirm: _neverConfirm)
              .then((result) => first = result),
        );
        _settle(async);
        expect(subject.state.savingBusinessHours, isTrue);

        // 日本時間 11-13 0:00。
        subject.clock.current = DateTime.utc(2026, 11, 12, 15);
        async.elapse(const Duration(minutes: 10));
        _settle(async);
        expect(subject.state.today, _nov13);
        expect(subject.state.savingBusinessHours, isTrue);

        ScheduleWriteResult? second = const ScheduleWriteSucceeded();
        unawaited(
          subject
              .saveFridayClosed(confirm: _neverConfirm)
              .then((result) => second = result),
        );
        _settle(async);
        expect(second, isNull);

        gate.complete();
        _settle(async);
        expect(first, isA<ScheduleWriteSucceeded>());
        expect(subject.storeSettings.writes, ['saveBusinessHours']);
        expect(subject.state.savingBusinessHours, isFalse);
      });
    });
  });

  group('予約の決まりの保存', () {
    test('保存の直前の値に、変えた項目だけを入れて書く。今と同じなら書かない', () async {
      final subject = _Subject();
      await subject.settle();
      // シートを開いた時点の値。
      final opened = subject.state.bookingRules.requireValue;
      // シートを開いている間に、ほかの端末で締切が変わる。
      subject.storeSettings.bookingRules.emit(
        opened.copyWith(sameDayCutoffHours: 3),
      );
      await subject.settle();

      final unchanged = await subject.viewModel.saveBookingRules(
        opened,
        (rules) => rules.copyWith(bookingDaysAhead: opened.bookingDaysAhead),
      );
      expect(unchanged, isNull);
      expect(subject.storeSettings.writes, isEmpty);

      final saved = await subject.viewModel.saveBookingRules(
        opened,
        (rules) => rules.copyWith(bookingDaysAhead: 90),
      );
      expect(saved, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.bookingRules.value.bookingDaysAhead, 90);
      // ほかの端末で変わった締切を、元に戻さない。
      expect(subject.storeSettings.bookingRules.value.sameDayCutoffHours, 3);
    });

    test('処理中の二度呼びでは、書き込みは 1 回。失敗は、失敗を返して記録する', () async {
      final subject = _Subject();
      await subject.settle();
      final opened = subject.state.bookingRules.requireValue;
      final gate = subject.storeSettings.writeGate = Completer<void>();
      subject.storeSettings.nextWriteError = const WriteNetworkException();

      final first = subject.viewModel.saveBookingRules(
        opened,
        (rules) => rules.copyWith(bookingDaysAhead: 90),
      );
      expect(subject.state.savingBookingRules, isTrue);
      final second = await subject.viewModel.saveBookingRules(
        opened,
        (rules) => rules.copyWith(bookingDaysAhead: 60),
      );
      expect(second, isNull);

      gate.complete();
      expect(await first, isA<ScheduleWriteFailed>());
      expect(subject.storeSettings.writes, ['saveBookingRules']);
      expect(subject.logger.errors, ['予約の決まりの設定を保存できませんでした']);
      expect(subject.state.savingBookingRules, isFalse);
    });
  });

  group('3 つの保存は、処理中を別々に持つ（#202 要件 26）', () {
    test('1 つが処理中でも、ほかの 2 つは保存できる', () async {
      final subject = _Subject();
      await subject.settle();
      final gate = subject.storeSettings.writeGate = Completer<void>();
      final opened = subject.state.bookingRules.requireValue;

      final hours = subject.saveFridayClosed(confirm: _neverConfirm);
      await subject.settle();
      expect(subject.state.savingBusinessHours, isTrue);
      expect(subject.state.savingClosedDays, isFalse);
      expect(subject.state.savingBookingRules, isFalse);

      final closed = subject.viewModel.addClosedDate(
        _nov25,
        confirm: _neverConfirm,
      );
      await subject.settle();
      expect(subject.state.savingClosedDays, isTrue);
      expect(subject.state.savingBookingRules, isFalse);

      final rules = subject.viewModel.saveBookingRules(
        opened,
        (rules) => rules.copyWith(bookingDaysAhead: 90),
      );
      expect(subject.state.savingBookingRules, isTrue);
      expect(subject.storeSettings.writes, [
        'saveBusinessHours',
        'addClosedDate:2026-11-25',
        'saveBookingRules',
      ]);

      gate.complete();
      expect(await hours, isA<ScheduleWriteSucceeded>());
      expect(await closed, isA<ScheduleWriteSucceeded>());
      expect(await rules, isA<ScheduleWriteSucceeded>());
      expect(subject.state.savingBusinessHours, isFalse);
      expect(subject.state.savingClosedDays, isFalse);
      expect(subject.state.savingBookingRules, isFalse);
    });
  });

  group('画面を閉じたあと（#87 要件 36）', () {
    /// 画面を閉じて、ViewModel が破棄されるまで待つ。
    Future<void> close(_Subject subject) async {
      subject.subscription.close();
      await subject.settle();
      expect(subject.container.exists(subject.provider), isFalse);
    }

    test('営業時間の書き込みの間に閉じても、書き込みを続けて結果を返す', () async {
      final subject = _Subject();
      await subject.settle();
      final gate = subject.storeSettings.writeGate = Completer<void>();

      final saving = subject.saveFridayClosed(confirm: _neverConfirm);
      await subject.settle();
      await close(subject);

      gate.complete();
      expect(await saving, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.businessHours.value, _fridayClosed());
    });

    test('休業日の書き込みの間に閉じても、書き込みを続けて結果を返す', () async {
      final subject = _Subject();
      await subject.settle();
      final gate = subject.storeSettings.writeGate = Completer<void>();

      final adding = subject.viewModel.addClosedDate(
        _nov25,
        confirm: _neverConfirm,
      );
      await subject.settle();
      await close(subject);

      gate.complete();
      expect(await adding, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.closed.value, {_nov25});
    });

    test('予約の決まりの書き込みの間に閉じても、書き込みを続け、失敗も返して記録する', () async {
      final subject = _Subject();
      await subject.settle();
      final opened = subject.state.bookingRules.requireValue;
      final gate = subject.storeSettings.writeGate = Completer<void>();
      subject.storeSettings.nextWriteError = const WriteNetworkException();

      final saving = subject.viewModel.saveBookingRules(
        opened,
        (rules) => rules.copyWith(bookingDaysAhead: 90),
      );
      await subject.settle();
      await close(subject);

      gate.complete();
      expect(await saving, isA<ScheduleWriteFailed>());
      expect(subject.storeSettings.writes, ['saveBookingRules']);
      expect(subject.logger.errors, ['予約の決まりの設定を保存できませんでした']);
    });

    test('予約の数え上げの間に閉じたら、書き込まずに null を返す', () async {
      final reservations = FakeReservationRepository(
        reservations: _fridayReservation(),
      );
      final subject = _Subject(reservations: reservations);
      await subject.settle();
      final gate = reservations.fetchBookedGate = Completer<void>();

      final saving = subject.saveFridayClosed(confirm: _neverConfirm);
      await subject.settle();
      await close(subject);

      gate.complete();
      expect(await saving, isNull);
      expect(subject.storeSettings.writes, isEmpty);
    });

    test('確認を出している間に閉じたら、「保存する」を選んでも書き込まずに null を返す', () async {
      final subject = _Subject(
        reservations: FakeReservationRepository(
          reservations: _fridayReservation(),
        ),
      );
      await subject.settle();
      final confirming = Completer<bool>();

      final adding = subject.viewModel.addClosedDate(
        _nov13,
        confirm: (_) => confirming.future,
      );
      await subject.settle();
      await close(subject);

      confirming.complete(true);
      expect(await adding, isNull);
      expect(subject.storeSettings.writes, isEmpty);
    });

    test('破棄されたあとに認証の失効のあとのログアウトを呼んでも、ログアウトする（#99）', () async {
      final subject = _Subject();
      await subject.settle();
      final signOut = subject.viewModel.signOutAfterSessionExpired;
      await close(subject);

      await signOut();

      expect(subject.auth.calls, contains('signOut'));
    });
  });

  group('認証の失効のあとのログアウト', () {
    test('ログアウトする。失敗したら記録して投げる', () async {
      final subject = _Subject();
      await subject.settle();

      await subject.viewModel.signOutAfterSessionExpired();
      expect(subject.auth.calls, contains('signOut'));

      subject.auth.signOutError = const AuthNetworkException();
      await expectLater(
        subject.viewModel.signOutAfterSessionExpired(),
        throwsA(isA<AuthNetworkException>()),
      );
      expect(subject.logger.errors, ['認証の失効のあと、ログアウトできませんでした']);
    });
  });
}
