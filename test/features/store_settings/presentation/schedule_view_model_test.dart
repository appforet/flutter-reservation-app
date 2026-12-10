// 営業時間・予約枠の ViewModel の単体テスト（#202 テストの方針 1・2、#281 テストの方針 1）。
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

  /// 金曜を定休日に編集して、「保存する」を押す。
  Future<ScheduleWriteResult?> saveFridayClosed({
    required ConfirmSettingsImpact confirm,
  }) {
    viewModel.editDay(_friday, DayHours.defaultClosed);
    return viewModel.save(confirm: confirm);
  }

  /// 予約を受け付ける期間を [days] に選ぶ（画面の値だけを変える）。
  void chooseBookingDaysAhead(int days) => viewModel.editBookingRules(
    (rules) => rules.copyWith(bookingDaysAhead: days),
  );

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
      expect(subject.state.saving, isFalse);
      expect(subject.state.hasChanges, isFalse);
      expect(subject.state.canSave, isFalse);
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
      expect(subject.state.canSave, isFalse);
      expect(
        await subject.viewModel.save(confirm: _neverConfirm),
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
      // 変えた項目がないので、押せない（#281 要件 3）。
      expect(subject.state.hasChanges, isFalse);
      expect(subject.state.canSave, isFalse);
    });

    test('曜日の欄を変えると、画面の値と押せるかが変わり、保存はしない（#281 要件 1・3）', () async {
      final subject = _Subject();
      await subject.settle();

      subject.viewModel.editDay(_friday, DayHours.defaultClosed);
      expect(
        subject.state.businessHoursDraft?.byWeekday[_friday],
        DayHours.defaultClosed,
      );
      expect(subject.state.hasChanges, isTrue);
      expect(subject.state.canSave, isTrue);
      expect(subject.storeSettings.writes, isEmpty);

      subject.viewModel.editDay(
        _friday,
        const DayHours(
          isOpen: true,
          openTime: JstTime(18, 0),
          closeTime: JstTime(10, 0),
        ),
      );
      expect(subject.state.hasChanges, isTrue);
      expect(subject.state.canSave, isFalse);

      // 保存済みの値に戻したら、変えた項目でなくなる。
      subject.viewModel.editDay(_friday, seedBusinessHours.byWeekday[_friday]!);
      expect(subject.state.hasChanges, isFalse);
      expect(subject.state.canSave, isFalse);
    });

    test('編集していなければ、ほかの端末で変わった営業時間をそのまま出す', () async {
      final subject = _Subject();
      await subject.settle();

      subject.storeSettings.businessHours.emit(_fridayClosed());
      await subject.settle();

      expect(subject.state.businessHoursDraft, _fridayClosed());
    });

    test('ほかの端末で変わった営業時間が届いたら、変えていない曜日だけを届いた値にする（#281 要件 10）', () async {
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
        DayHours.defaultClosed,
      );
      expect(subject.state.hasChanges, isTrue);
    });

    test('届いた値が編集と同じになった曜日は、変えた項目でなくなる（#281 要件 10）', () async {
      final subject = _Subject();
      await subject.settle();
      subject.viewModel.editDay(_friday, DayHours.defaultClosed);

      subject.storeSettings.businessHours.emit(_fridayClosed());
      await subject.settle();

      expect(subject.state.businessHoursDraft, _fridayClosed());
      expect(subject.state.hasChanges, isFalse);
      expect(subject.state.canSave, isFalse);
    });

    test('定休日に戻したら、画面に出ない時刻が違っても、変えた項目でなくなる（PR #285 のレビュー）', () async {
      final subject = _Subject();
      await subject.settle();
      final monday =
          subject.state.businessHoursDraft!.byWeekday[DateTime.monday]!;
      expect(monday.isOpen, isFalse);

      // 営業にして開始を 11:00 にしてから、定休日に戻す（時刻は 11:00 のまま）。
      final opened = monday.copyWith(
        isOpen: true,
        openTime: const JstTime(11, 0),
      );
      subject.viewModel
        ..editDay(DateTime.monday, opened)
        ..editDay(DateTime.monday, opened.copyWith(isOpen: false));

      expect(subject.state.hasChanges, isFalse);
      expect(subject.state.canSave, isFalse);
    });

    test('定休日にした曜日は、定休日の値が届いたら、時刻が違っても変えた項目でなくなる（PR #285 のレビュー）', () async {
      // 金曜は営業 9:00〜18:00（定休日の既定の時刻 10:00〜19:00 と違う）。
      const fridayOpen = DayHours(
        isOpen: true,
        openTime: JstTime(9, 0),
        closeTime: JstTime(18, 0),
      );
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(
          hours: seedBusinessHours.withDay(_friday, fridayOpen),
        ),
      );
      await subject.settle();
      subject.viewModel.editDay(_friday, fridayOpen.copyWith(isOpen: false));
      expect(subject.state.hasChanges, isTrue);

      // ほかの端末で金曜を定休日にした（本物の読み方では、定休日は既定の時刻で届く）。
      subject.storeSettings.businessHours.emit(_fridayClosed());
      await subject.settle();

      expect(subject.state.hasChanges, isFalse);
      expect(subject.state.canSave, isFalse);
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

  group('休業日の編集（#281 要件 5〜8・10）', () {
    test('足すと一覧に日付の順で入り、保存はしない。「保存する」を押せる（要件 1・5）', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(closedDates: {_nov25}),
      );
      await subject.settle();

      subject.viewModel.addClosedDate(_nov13);

      expect(subject.state.closedDates.requireValue, [_nov13, _nov25]);
      expect(subject.state.hasChanges, isTrue);
      expect(subject.state.canSave, isTrue);
      expect(subject.storeSettings.writes, isEmpty);
    });

    test('外すと一覧から消え、保存はしない（要件 1・5）', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(closedDates: {_nov25}),
      );
      await subject.settle();

      subject.viewModel.removeClosedDate(_nov25);

      expect(subject.state.closedDates.requireValue, isEmpty);
      expect(subject.state.canSave, isTrue);
      expect(subject.storeSettings.writes, isEmpty);
    });

    test('足して保存していない日を外すと、足す前に戻る（要件 6）', () async {
      final subject = _Subject();
      await subject.settle();

      subject.viewModel
        ..addClosedDate(_nov13)
        ..removeClosedDate(_nov13);

      expect(subject.state.closedDates.requireValue, isEmpty);
      expect(subject.state.hasChanges, isFalse);
      expect(subject.state.canSave, isFalse);
    });

    test('外して保存していない日をもう一度足すと、外したことを取り消す（要件 6）', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(closedDates: {_nov25}),
      );
      await subject.settle();

      subject.viewModel
        ..removeClosedDate(_nov25)
        ..addClosedDate(_nov25);

      expect(subject.state.closedDates.requireValue, [_nov25]);
      expect(subject.state.hasChanges, isFalse);
    });

    test('保存済みの休業日をもう一度足しても、何も変えない（要件 6）', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(closedDates: {_nov25}),
      );
      await subject.settle();

      subject.viewModel.addClosedDate(_nov25);

      expect(subject.state.closedDates.requireValue, [_nov25]);
      expect(subject.state.hasChanges, isFalse);
    });

    test('過去の日は足さない。「今日」は足す時点の時計で決める（要件 7）', () async {
      // 日本時間 11-12 23:50。
      final subject = _Subject(now: DateTime.utc(2026, 11, 12, 14, 50));
      await subject.settle();

      subject.viewModel.addClosedDate(_today.addDays(-1));
      expect(subject.state.hasChanges, isFalse);

      // 日本時間 11-13 0:10（0 時のタイマーより先に足す）。
      subject.clock.current = DateTime.utc(2026, 11, 12, 15, 10);
      subject.viewModel.addClosedDate(_today);
      expect(subject.state.hasChanges, isFalse);

      subject.viewModel.addClosedDate(_nov13);
      expect(subject.state.closedDates.requireValue, [_nov13]);
    });

    test('開いたまま 0 時をまたいだら、過去になった足した日・外した日を変更から外す。ほかの編集は残す（要件 7・8）', () {
      fakeAsync((async) {
        // 日本時間 11-12 23:50。保存済みの今日（11/12）を外し、11/13 を足す。
        final subject = _Subject(
          storeSettings: FakeStoreSettingsRepository(closedDates: {_today}),
          now: DateTime.utc(2026, 11, 12, 14, 50),
        );
        _settle(async);
        subject.viewModel
          ..removeClosedDate(_today)
          ..addClosedDate(_nov13);
        subject.chooseBookingDaysAhead(90);

        // 日本時間 11-13 0:00。11/12 は過去になるので、外したことは変更でなくなる。
        subject.clock.current = DateTime.utc(2026, 11, 12, 15);
        async.elapse(const Duration(minutes: 10));
        _settle(async);
        expect(subject.state.closedDates.requireValue, [_nov13]);

        // 11/13 も過去になると、足したことも変更でなくなる。予約の決まりの編集は残る。
        subject.clock.current = DateTime.utc(2026, 11, 13, 15);
        async.elapse(const Duration(days: 1));
        _settle(async);
        expect(subject.state.closedDates.requireValue, isEmpty);
        expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 90);

        // 予約の決まりを戻すと、変更はなくなる（見えない休業日の変更が残らない）。
        subject.chooseBookingDaysAhead(BookingRules.defaults.bookingDaysAhead);
        expect(subject.state.hasChanges, isFalse);
        expect(subject.state.canSave, isFalse);
      });
    });

    test(
      'ほかの端末の休業日が届いたら、変えていない日は届いた値にし、届いた値が編集と同じになった日は変えた項目でなくなる（要件 9・10）',
      () async {
        const nov20 = JstDate(2026, 11, 20);
        final subject = _Subject(
          storeSettings: FakeStoreSettingsRepository(closedDates: {_nov25}),
        );
        await subject.settle();
        subject.viewModel
          ..addClosedDate(_nov13)
          ..removeClosedDate(_nov25);

        // ほかの端末で 11/20 を足した。編集はそのまま。
        subject.storeSettings.closed.emit({nov20, _nov25});
        await subject.settle();
        expect(subject.state.closedDates.requireValue, [_nov13, nov20]);
        expect(subject.state.hasChanges, isTrue);

        // ほかの端末で 11/13 を足し、11/25 を外した（この画面の編集と同じになった）。
        subject.storeSettings.closed.emit({_nov13, nov20});
        await subject.settle();
        expect(subject.state.closedDates.requireValue, [_nov13, nov20]);
        expect(subject.state.hasChanges, isFalse);

        // 届いた値と同じになった日は、変えた項目でなくなっている（11/25 がまた足されて
        // 届いたら、そのまま出す）。
        subject.storeSettings.closed.emit({_nov13, nov20, _nov25});
        await subject.settle();
        expect(subject.state.closedDates.requireValue, [_nov13, nov20, _nov25]);
      },
    );

    test('日付の選択で選べる最初の日は、押した時点の時計の今日', () async {
      final subject = _Subject(now: DateTime.utc(2026, 11, 12, 14, 50));
      await subject.settle();

      expect(subject.viewModel.closedDayFirstSelectable(), _today);
      subject.clock.current = DateTime.utc(2026, 11, 12, 15, 10);
      expect(subject.viewModel.closedDayFirstSelectable(), _nov13);
    });
  });

  group('「保存する」の流れ（#281 要件 11）', () {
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
      expect(subject.state.canSave, isFalse);

      expect(
        await subject.viewModel.save(confirm: _neverConfirm),
        isNull,
      );
      expect(subject.storeSettings.writes, isEmpty);
    });

    test('予約にかからなければ、確かめずに保存する', () async {
      final subject = _Subject();
      await subject.settle();

      final result = await subject.saveFridayClosed(confirm: _neverConfirm);

      expect(result, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['saveSchedule']);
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
      expect(subject.state.saving, isFalse);
      expect(subject.logger.errors, ['設定の変更の確認を出せませんでした']);

      final saved = await subject.saveFridayClosed(
        confirm: (count) async => true,
      );
      expect(saved, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['saveSchedule']);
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
      expect(subject.state.saving, isFalse);
      expect(
        await subject.saveFridayClosed(confirm: _neverConfirm),
        isNull,
      );

      confirming.complete(true);
      expect(await first, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['saveSchedule']);
    });

    test('書き込みの失敗は、失敗を返して記録する', () async {
      final subject = _Subject();
      await subject.settle();
      subject.storeSettings.nextWriteError = const WriteNetworkException();

      final result = await subject.saveFridayClosed(confirm: _neverConfirm);

      expect(result, isA<ScheduleWriteFailed>());
      expect(subject.logger.errors, ['営業時間・予約枠の設定を保存できませんでした']);
      expect(subject.state.saving, isFalse);
    });

    test('処理中の二度呼びでは、書き込みは 1 回。処理中にデータが更新されても、処理中のまま', () async {
      final subject = _Subject();
      await subject.settle();
      final gate = subject.storeSettings.writeGate = Completer<void>();

      final first = subject.saveFridayClosed(confirm: _neverConfirm);
      await subject.settle();
      expect(subject.state.saving, isTrue);

      final second = await subject.saveFridayClosed(confirm: _neverConfirm);
      expect(second, isNull);

      // 処理中に、ほかの端末で予約の決まりが変わる（build が走り直す）。
      subject.storeSettings.bookingRules.emit(
        BookingRules.defaults.copyWith(bookingDaysAhead: 90),
      );
      await subject.settle();
      expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 90);
      expect(subject.state.saving, isTrue);

      gate.complete();
      expect(await first, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['saveSchedule']);
      expect(subject.state.saving, isFalse);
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
        expect(subject.state.saving, isTrue);

        // 日本時間 11-13 0:00。
        subject.clock.current = DateTime.utc(2026, 11, 12, 15);
        async.elapse(const Duration(minutes: 10));
        _settle(async);
        expect(subject.state.today, _nov13);
        expect(subject.state.saving, isTrue);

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
        expect(subject.storeSettings.writes, ['saveSchedule']);
        expect(subject.state.saving, isFalse);
      });
    });

    test('保存の処理中に日付が変わり、足した日が昨日になっても、一覧に戻さない（#281 要件 7）', () {
      fakeAsync((async) {
        // 日本時間 11-12 23:50 に、今日（11/12）を休業日に足して保存する。
        final subject = _Subject(now: DateTime.utc(2026, 11, 12, 14, 50));
        _settle(async);
        final gate = subject.storeSettings.writeGate = Completer<void>();
        subject.viewModel.addClosedDate(_today);

        ScheduleWriteResult? result;
        unawaited(
          subject.viewModel
              .save(confirm: _neverConfirm)
              .then((value) => result = value),
        );
        _settle(async);

        // 書き込みが終わる前に、日本時間 11-13 0:00 を回り、新しい今日からの一覧が届く。
        subject.clock.current = DateTime.utc(2026, 11, 12, 15);
        async.elapse(const Duration(minutes: 10));
        _settle(async);
        expect(subject.state.today, _nov13);
        expect(subject.state.closedDates.requireValue, isEmpty);

        gate.complete();
        _settle(async);
        expect(result, isA<ScheduleWriteSucceeded>());
        expect(subject.state.closedDates.requireValue, isEmpty);
        expect(subject.state.hasChanges, isFalse);
        expect(subject.state.canSave, isFalse);
      });
    });
  });

  group('予約の決まりの編集（#281 要件 1・9・10）', () {
    test('選ぶと画面の値だけが変わり、保存しない。保存済みの値に戻したら変えた項目でなくなる', () async {
      final subject = _Subject();
      await subject.settle();

      subject.chooseBookingDaysAhead(90);
      expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 90);
      expect(subject.state.hasChanges, isTrue);
      expect(subject.state.canSave, isTrue);
      expect(subject.storeSettings.writes, isEmpty);

      subject.viewModel.editBookingRules(
        (rules) => rules.copyWith(slotIntervalMinutes: 60),
      );
      expect(subject.state.bookingRules.requireValue.slotIntervalMinutes, 60);

      subject.chooseBookingDaysAhead(BookingRules.defaults.bookingDaysAhead);
      subject.viewModel.editBookingRules(
        (rules) => rules.copyWith(slotIntervalMinutes: 30),
      );
      expect(subject.state.bookingRules.requireValue, BookingRules.defaults);
      expect(subject.state.hasChanges, isFalse);
      expect(subject.state.canSave, isFalse);
    });

    test('当日予約の締切の「受け付けない」（null）も、変えた項目にする', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(
          rules: BookingRules.defaults.copyWith(sameDayCutoffHours: 2),
        ),
      );
      await subject.settle();

      subject.viewModel.editBookingRules(
        (rules) => rules.copyWith(sameDayCutoffHours: null),
      );

      expect(subject.state.bookingRules.requireValue.sameDayCutoffHours, null);
      expect(subject.state.canSave, isTrue);
    });

    test('ほかの端末の変更が届いたら、変えていない項目だけを届いた値にする', () async {
      final subject = _Subject();
      await subject.settle();
      subject.chooseBookingDaysAhead(90);

      subject.storeSettings.bookingRules.emit(
        BookingRules.defaults.copyWith(
          bookingDaysAhead: 60,
          sameDayCutoffHours: 3,
        ),
      );
      await subject.settle();

      expect(
        subject.state.bookingRules.requireValue,
        BookingRules.defaults.copyWith(
          bookingDaysAhead: 90,
          sameDayCutoffHours: 3,
        ),
      );
      expect(subject.state.hasChanges, isTrue);

      // 届いた値が編集と同じになったら、変えた項目でなくなる。
      subject.storeSettings.bookingRules.emit(
        BookingRules.defaults.copyWith(
          bookingDaysAhead: 90,
          sameDayCutoffHours: 3,
        ),
      );
      await subject.settle();
      expect(subject.state.hasChanges, isFalse);
    });
  });

  group('「保存する」を押せるか（#281 要件 3）', () {
    test('3 つのどれかが読み込み中・失敗の間は押せず、ほかの部分の編集は残る', () async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.closed.error = Exception('unavailable');
      final subject = _Subject(storeSettings: storeSettings);
      await subject.settle();

      subject.viewModel.editDay(_friday, DayHours.defaultClosed);
      subject.chooseBookingDaysAhead(90);
      expect(subject.state.hasChanges, isTrue);
      expect(subject.state.canSave, isFalse);
      expect(await subject.viewModel.save(confirm: _neverConfirm), isNull);

      storeSettings.closed.error = null;
      subject.viewModel.retryClosedDates();
      await subject.settle();

      expect(subject.state.businessHoursDraft, _fridayClosed());
      expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 90);
      expect(subject.state.canSave, isTrue);
    });

    test('予約の決まりを読めていない間は押せない。営業時間の編集はできる', () async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.bookingRules.hold = true;
      final subject = _Subject(storeSettings: storeSettings);
      await subject.settle();

      subject.viewModel.editDay(_friday, DayHours.defaultClosed);
      subject.chooseBookingDaysAhead(90);
      expect(subject.state.businessHoursDraft, _fridayClosed());
      expect(subject.state.bookingRules.isLoading, isTrue);
      expect(subject.state.canSave, isFalse);

      storeSettings.bookingRules.release();
      await subject.settle();
      expect(subject.state.canSave, isTrue);
      // 読めていない間の選択は、受け付けていない。
      expect(
        subject.state.bookingRules.requireValue.bookingDaysAhead,
        BookingRules.defaults.bookingDaysAhead,
      );
    });

    test('開いたまま 0 時をまたいで休業日の一覧を読み直している間は押せない。編集は消えない', () {
      fakeAsync((async) {
        // 日本時間 11-12 23:50。
        final storeSettings = FakeStoreSettingsRepository();
        final subject = _Subject(
          storeSettings: storeSettings,
          now: DateTime.utc(2026, 11, 12, 14, 50),
        );
        _settle(async);
        subject.chooseBookingDaysAhead(90);
        expect(subject.state.canSave, isTrue);

        storeSettings.closed.hold = true;
        // 日本時間 11-13 0:00。
        subject.clock.current = DateTime.utc(2026, 11, 12, 15);
        async.elapse(const Duration(minutes: 10));
        _settle(async);
        expect(subject.state.closedDates.isLoading, isTrue);
        expect(subject.state.canSave, isFalse);
        expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 90);

        storeSettings.closed.release();
        _settle(async);
        expect(subject.state.canSave, isTrue);
      });
    });
  });

  group('「保存する」の結果（#281 要件 12・14）', () {
    test('営業時間と予約の決まりの変えた項目を、1 回でまとめて書く。予約の決まりだけなら数えない', () async {
      final subject = _Subject();
      await subject.settle();
      subject.viewModel.editDay(_friday, DayHours.defaultClosed);
      subject.chooseBookingDaysAhead(90);

      final result = await subject.viewModel.save(confirm: _neverConfirm);

      expect(result, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['saveSchedule']);
      expect(subject.storeSettings.businessHours.value, _fridayClosed());
      expect(subject.storeSettings.bookingRules.value.bookingDaysAhead, 90);

      // 予約の決まりだけの変更は、予約を数えない（#281 要件 13）。
      final reservations = subject.reservations;
      final readsBefore = reservations.fetchBookedRanges.length;
      subject.chooseBookingDaysAhead(60);
      expect(
        await subject.viewModel.save(confirm: _neverConfirm),
        isA<ScheduleWriteSucceeded>(),
      );
      expect(reservations.fetchBookedRanges.length, readsBefore);
    });

    test('営業時間と休業日の変更を 1 回でまとめて書き、予約にかかる件数を 1 回でまとめて確かめる（要件 2・11）', () async {
      // 金曜（11/13）10:00 と、金曜（11/20）10:00 の予約。
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(closedDates: {_nov25}),
        reservations: FakeReservationRepository(
          reservations: [
            ..._fridayReservation(),
            Reservation(
              id: 'nov20-10',
              menuName: '全身整体',
              durationMinutes: 60,
              priceYen: 6000,
              startAt: const JstDate(2026, 11, 20).at(const JstTime(10, 0)),
              status: ReservationStatus.booked,
            ),
          ],
        ),
      );
      await subject.settle();
      // 金曜を定休日にし、同じ金曜の 11/13 と、11/20 も休業日に足し、11/25 を外す。
      subject.viewModel
        ..editDay(_friday, DayHours.defaultClosed)
        ..addClosedDate(_nov13)
        ..addClosedDate(const JstDate(2026, 11, 20))
        ..removeClosedDate(_nov25);
      final counts = <int>[];

      final result = await subject.viewModel.save(
        confirm: (count) async {
          counts.add(count);
          return true;
        },
      );

      // 11/13 の予約は、定休日と休業日の両方にかかるが 1 件と数える。11/20 も金曜。
      expect(counts, [2]);
      expect(result, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['saveSchedule']);
      expect(subject.storeSettings.businessHours.value, _fridayClosed());
      expect(subject.storeSettings.closed.value, {
        _nov13,
        const JstDate(2026, 11, 20),
      });
    });

    test('休業日を足すだけでも予約にかかれば確かめ、「戻る」なら書かず編集を残す（要件 11）', () async {
      final subject = _Subject(
        reservations: FakeReservationRepository(
          reservations: _fridayReservation(),
        ),
      );
      await subject.settle();
      subject.viewModel.addClosedDate(_nov13);

      final result = await subject.viewModel.save(confirm: (_) async => false);

      expect(result, isA<ScheduleWriteDeclined>());
      expect(subject.storeSettings.writes, isEmpty);
      expect(subject.state.closedDates.requireValue, [_nov13]);
      expect(subject.state.canSave, isTrue);
    });

    test('休業日を外すだけなら、予約を数えない（要件 13）', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(closedDates: {_nov13}),
        reservations: FakeReservationRepository(
          reservations: _fridayReservation(),
        ),
      );
      await subject.settle();
      subject.viewModel.removeClosedDate(_nov13);

      final result = await subject.viewModel.save(confirm: _neverConfirm);

      expect(result, isA<ScheduleWriteSucceeded>());
      expect(subject.reservations.fetchBookedRanges, isEmpty);
      expect(subject.storeSettings.closed.value, isEmpty);
    });

    test('保存する時点の時計で今日を求め直し、今日より前の足した日は数えず書かない（要件 7）', () async {
      final subject = _Subject(
        reservations: FakeReservationRepository(
          reservations: _fridayReservation(),
        ),
      );
      await subject.settle();
      subject.viewModel
        ..addClosedDate(_nov13)
        ..addClosedDate(_nov25);

      // 0 時のタイマーが遅れて（端末のスリープ中など）、日本時間 11-14 0:10 になった。
      subject.clock.current = DateTime.utc(2026, 11, 13, 15, 10);
      final result = await subject.viewModel.save(confirm: _neverConfirm);

      expect(result, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.closed.value, {_nov25});
      expect(subject.storeSettings.lastScheduleChanges?.addedClosedDates, {
        _nov25,
      });
    });

    test('変更が今日より前になった休業日だけなら、書かずに null を返し、今日を求め直す（要件 7）', () async {
      final subject = _Subject();
      await subject.settle();
      subject.viewModel.addClosedDate(_nov13);

      // 0 時のタイマーが遅れて、日本時間 11-14 0:10 になった。
      subject.clock.current = DateTime.utc(2026, 11, 13, 15, 10);
      final result = await subject.viewModel.save(confirm: _neverConfirm);
      await subject.settle();

      expect(result, isNull);
      expect(subject.storeSettings.writes, isEmpty);
      expect(subject.state.today, const JstDate(2026, 11, 14));
      expect(subject.state.closedDates.requireValue, isEmpty);
      expect(subject.state.hasChanges, isFalse);
      expect(subject.state.canSave, isFalse);
    });

    test('成功したら、変えた項目を消し、押せなくする', () async {
      final subject = _Subject();
      await subject.settle();
      subject.chooseBookingDaysAhead(90);

      await subject.viewModel.save(confirm: _neverConfirm);

      expect(subject.state.hasChanges, isFalse);
      expect(subject.state.canSave, isFalse);
      expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 90);
    });

    test('購読の新しい値が書き込みの完了より前に届いても、古い値に戻らず、押せない', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(closedDates: {_nov25}),
      );
      await subject.settle();
      final gate = subject.storeSettings.writeGate = Completer<void>();
      subject.viewModel
        ..editDay(_friday, DayHours.defaultClosed)
        ..addClosedDate(_nov13)
        ..removeClosedDate(_nov25);
      subject.chooseBookingDaysAhead(90);

      final saving = subject.viewModel.save(confirm: _neverConfirm);
      await subject.settle();
      // 書いた値が、完了より前に届いた。
      subject.storeSettings.businessHours.emit(_fridayClosed());
      subject.storeSettings.bookingRules.emit(
        BookingRules.defaults.copyWith(bookingDaysAhead: 90),
      );
      subject.storeSettings.closed.emit({_nov13});
      await subject.settle();
      expect(subject.state.businessHoursDraft, _fridayClosed());
      expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 90);
      expect(subject.state.closedDates.requireValue, [_nov13]);

      gate.complete();
      expect(await saving, isA<ScheduleWriteSucceeded>());
      await subject.settle();
      expect(subject.state.businessHoursDraft, _fridayClosed());
      expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 90);
      expect(subject.state.closedDates.requireValue, [_nov13]);
      expect(subject.state.canSave, isFalse);
    });

    test('購読の新しい値が書き込みの完了より後に届いても、その間に古い値に戻らず、押せない', () async {
      final storeSettings = FakeStoreSettingsRepository()
        ..deliverWrites = false;
      final subject = _Subject(storeSettings: storeSettings);
      await subject.settle();
      subject.viewModel.editDay(_friday, DayHours.defaultClosed);
      subject.chooseBookingDaysAhead(90);

      expect(
        await subject.viewModel.save(confirm: _neverConfirm),
        isA<ScheduleWriteSucceeded>(),
      );
      expect(subject.state.businessHoursDraft, _fridayClosed());
      expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 90);
      expect(subject.state.canSave, isFalse);

      // 古い値が流し直されても（読み込み元だけが変わったときなど）、ほかの設定が
      // 届いて build が走り直しても、戻さない。
      storeSettings.businessHours.emit(seedBusinessHours);
      storeSettings.bookingRules.emit(BookingRules.defaults);
      storeSettings.closed.emit({_nov25});
      await subject.settle();
      expect(subject.state.closedDates.requireValue, [_nov25]);
      expect(subject.state.businessHoursDraft, _fridayClosed());
      expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 90);
      expect(subject.state.canSave, isFalse);

      storeSettings.deliverSaved();
      await subject.settle();
      expect(subject.state.businessHoursDraft, _fridayClosed());
      expect(subject.state.canSave, isFalse);

      // その後の、ほかの端末の変更は届く。
      storeSettings.bookingRules.emit(
        BookingRules.defaults.copyWith(bookingDaysAhead: 14),
      );
      await subject.settle();
      expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 14);
    });

    test('休業日も、購読の新しい値が書き込みの完了より後に届くまでの間に古い値に戻らず、押せない', () async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25})
        ..deliverWrites = false;
      final subject = _Subject(storeSettings: storeSettings);
      await subject.settle();
      subject.viewModel
        ..addClosedDate(_nov13)
        ..removeClosedDate(_nov25);

      expect(
        await subject.viewModel.save(confirm: _neverConfirm),
        isA<ScheduleWriteSucceeded>(),
      );
      expect(subject.state.closedDates.requireValue, [_nov13]);
      expect(subject.state.hasChanges, isFalse);
      expect(subject.state.canSave, isFalse);

      // 古い値が流し直されても、戻さない。
      storeSettings.closed.emit({_nov25});
      await subject.settle();
      expect(subject.state.closedDates.requireValue, [_nov13]);
      expect(subject.state.canSave, isFalse);

      storeSettings.deliverSaved();
      await subject.settle();
      expect(subject.state.closedDates.requireValue, [_nov13]);
      expect(subject.state.canSave, isFalse);
    });

    test('前の保存のあとに古い値を読んでいた画面から保存しても、前の保存で変えた項目を戻さない（#281 要件 19）', () async {
      final storeSettings = FakeStoreSettingsRepository()
        ..deliverWrites = false;
      final subject = _Subject(storeSettings: storeSettings);
      // 開き直した画面。前の保存の値は、まだ届いていない。
      final reopened = scheduleViewModelProvider(Object());
      subject.container.listen(reopened, (_, _) {});
      await subject.settle();

      subject.viewModel.editDay(_friday, DayHours.defaultClosed);
      subject.chooseBookingDaysAhead(90);
      final processing = subject.viewModel.save(confirm: _neverConfirm);

      final other = subject.container.read(reopened.notifier)
        ..editDay(DateTime.saturday, DayHours.defaultClosed)
        ..editBookingRules((rules) => rules.copyWith(slotIntervalMinutes: 60));
      expect(subject.container.read(reopened).canSave, isTrue);
      expect(await processing, isA<ScheduleWriteSucceeded>());
      expect(
        await other.save(confirm: _neverConfirm),
        isA<ScheduleWriteSucceeded>(),
      );
      storeSettings.deliverSaved();

      expect(
        storeSettings.businessHours.value,
        _fridayClosed().withDay(DateTime.saturday, DayHours.defaultClosed),
      );
      expect(
        storeSettings.bookingRules.value,
        BookingRules.defaults.copyWith(
          bookingDaysAhead: 90,
          slotIntervalMinutes: 60,
        ),
      );
    });

    test('書き込みの失敗・認証の失効は、失敗を返し、編集を残す', () async {
      final subject = _Subject();
      await subject.settle();
      subject.chooseBookingDaysAhead(90);
      subject.storeSettings.nextWriteError =
          const WriteSessionExpiredException();

      final result = await subject.viewModel.save(confirm: _neverConfirm);

      expect(
        result,
        isA<ScheduleWriteFailed>().having(
          (failed) => failed.error,
          'error',
          isA<WriteSessionExpiredException>(),
        ),
      );
      expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 90);
      expect(subject.state.canSave, isTrue);
      expect(subject.state.saving, isFalse);
    });

    test('書く営業時間（サーバーの最新の値）が保存できない形なら、書かずに失敗にする', () async {
      final subject = _Subject();
      await subject.settle();
      // サーバーには、コンソールで直接書いた 30 分単位でない土曜があり、この画面には
      // まだ届いていない。
      subject.storeSettings.serverBusinessHours = seedBusinessHours.withDay(
        DateTime.saturday,
        const DayHours(
          isOpen: true,
          openTime: JstTime(10, 0),
          closeTime: JstTime(19, 15),
        ),
      );
      subject.viewModel.editDay(_friday, DayHours.defaultClosed);
      expect(subject.state.canSave, isTrue);

      final result = await subject.viewModel.save(confirm: _neverConfirm);

      expect(
        result,
        isA<ScheduleWriteFailed>().having(
          (failed) => failed.error,
          'error',
          isA<WriteNetworkException>(),
        ),
      );
      expect(subject.storeSettings.businessHours.value, seedBusinessHours);
      expect(subject.state.businessHoursDraft, _fridayClosed());
      expect(subject.state.canSave, isTrue);
    });
  });

  group('処理中は 1 つ（#281 技術的な決定 2）', () {
    test('「保存する」の処理中は、編集・休業日の追加と削除・二度目の保存をしない', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(closedDates: {_nov25}),
      );
      await subject.settle();
      final gate = subject.storeSettings.writeGate = Completer<void>();
      subject.chooseBookingDaysAhead(90);

      final saving = subject.viewModel.save(confirm: _neverConfirm);
      expect(subject.state.saving, isTrue);

      subject.chooseBookingDaysAhead(60);
      subject.viewModel.editDay(_friday, DayHours.defaultClosed);
      expect(subject.state.bookingRules.requireValue.bookingDaysAhead, 90);
      expect(subject.state.businessHoursDraft, seedBusinessHours);
      expect(await subject.viewModel.save(confirm: _neverConfirm), isNull);
      subject.viewModel
        ..addClosedDate(_nov13)
        ..removeClosedDate(_nov25);
      expect(subject.state.closedDates.requireValue, [_nov25]);

      gate.complete();
      expect(await saving, isA<ScheduleWriteSucceeded>());
      expect(subject.storeSettings.writes, ['saveSchedule']);
      expect(subject.state.saving, isFalse);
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

    test('予約の決まりの書き込みの間に閉じても、書き込みを続け、失敗も返して記録する', () async {
      final subject = _Subject();
      await subject.settle();
      final gate = subject.storeSettings.writeGate = Completer<void>();
      subject.storeSettings.nextWriteError = const WriteNetworkException();
      subject.chooseBookingDaysAhead(90);

      final saving = subject.viewModel.save(confirm: _neverConfirm);
      await subject.settle();
      await close(subject);

      gate.complete();
      expect(await saving, isA<ScheduleWriteFailed>());
      expect(subject.storeSettings.writes, ['saveSchedule']);
      expect(subject.logger.errors, ['営業時間・予約枠の設定を保存できませんでした']);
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

      final saving = subject.saveFridayClosed(
        confirm: (_) => confirming.future,
      );
      await subject.settle();
      await close(subject);

      confirming.complete(true);
      expect(await saving, isNull);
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
