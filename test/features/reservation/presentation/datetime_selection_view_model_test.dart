// 日時選択の ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、偽物のリポジトリと固定の時計で、表示する値と操作を確かめる。
// 開いたまま時刻が進むときは、固定の時計の時刻を進め、タイマーは fake_async で進める
// （#202 技術的な決定 8）。
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/url/url_opener.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/domain/slot_availability.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_view_model.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_availability_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/fixed_clock.dart';
import '../../../support/recording_logger.dart';
import '../../../support/recording_url_opener.dart';

/// 日本時間 2026-11-12（木）9:00。
final DateTime _now = DateTime.parse('2026-11-12T09:00:00+09:00');

const _today = JstDate(2026, 11, 12);
const _friday = JstDate(2026, 11, 13);
const _ten = JstTime(10, 0);
const _eleven = JstTime(11, 0);

/// 60 分のメニュー。
final Menu _menu = seedMenus.first;

/// ViewModel を動かす準備。fake_async で動かすときは、`fakeAsync` の中で作る
/// （外で作ると、タイマーが fake_async の時計で進まない）。
class _Subject {
  _Subject({
    DateTime? now,
    BookingRules rules = BookingRules.defaults,
    bool selectMenu = true,
    bool holdRules = false,
  }) : clock = FixedClock(now ?? _now),
       storeSettings = FakeStoreSettingsRepository()
         ..bookingRules.emit(rules)
         ..bookingRules.hold = holdRules {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(
          storeSettings: storeSettings,
          availability: availability,
        ),
        clockProvider.overrideWithValue(clock),
        urlOpenerProvider.overrideWithValue(urlOpener),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
    if (selectMenu) {
      container.read(reservationFlowProvider.notifier).selectMenu(_menu);
    }
    // 画面を開く。画面が開いている間と同じく、購読を続ける（自動で破棄されないように）。
    subscription = container.listen(
      datetimeSelectionViewModelProvider,
      (_, _) {},
    );
  }

  final FixedClock clock;
  final FakeStoreSettingsRepository storeSettings;
  final availability = FakeAvailabilityRepository();
  final urlOpener = RecordingUrlOpener();
  final logger = RecordingLogger();
  late final ProviderContainer container;
  late final ProviderSubscription<DatetimeSelectionUiState?> subscription;

  DatetimeSelectionUiState get state =>
      container.read(datetimeSelectionViewModelProvider)!;

  DatetimeSelectionViewModel get viewModel =>
      container.read(datetimeSelectionViewModelProvider.notifier);

  /// [date] の [time] の予約枠の印。
  SlotMark markAt(JstDate date, JstTime time) =>
      state.availability.requireValue.markAt(date, time);

  /// 予約の決まり・営業時間・担当者・占有の記録が届くまで待つ。
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

/// fake_async の中で、予約の決まりなどが届くまで進める。
void _settle(FakeAsync async) {
  for (var i = 0; i < 10; i++) {
    async.elapse(Duration.zero);
  }
}

/// 表示を求め直すタイマー（Riverpod が破棄のために仕掛ける 0 秒のタイマーを除く）。
Iterable<FakeTimer> _refreshTimers(FakeAsync async) =>
    async.pendingTimers.where((timer) => timer.duration > Duration.zero);

void main() {
  group('表示する値', () {
    test('メニューを選んでいないときは、null', () {
      final subject = _Subject(selectMenu: false);

      expect(
        subject.container.read(datetimeSelectionViewModelProvider),
        isNull,
      );
    });

    test('予約の決まりを読み込んでいる間は、予約できる期間も空き枠も読み込み中', () async {
      final subject = _Subject(holdRules: true);
      await subject.settle();

      expect(subject.state.period.isLoading, isTrue);
      expect(subject.state.availability.isLoading, isTrue);
    });

    test('予約の決まりを読めないときは、予約できる期間が失敗。再試行で読み直す', () async {
      final subject = _Subject();
      await subject.settle();
      subject.storeSettings.bookingRules.error = Exception('unavailable');
      subject.viewModel.retryBookingRules();
      await subject.settle();
      expect(subject.state.period.hasError, isTrue);
      expect(subject.state.availability.hasError, isTrue);

      subject.storeSettings.bookingRules.error = null;
      subject.viewModel.retryBookingRules();
      await subject.settle();

      expect(subject.state.period.hasValue, isTrue);
      expect(subject.state.period.hasError, isFalse);
    });

    test('予約できる期間と、選んだメニューの空き枠を出す', () async {
      final subject = _Subject();
      await subject.settle();

      final state = subject.state;
      expect(state.menu, _menu);
      expect(state.period.requireValue.today, _today);
      expect(state.period.requireValue.first, _friday);
      expect(state.sameDayCutoffHours, isNull);
      expect(subject.markAt(_friday, _ten), SlotMark.available);
      expect(state.selected, isNull);
    });

    test('占有の記録を読めないときは、空き枠が失敗。再試行で読み直す', () async {
      final subject = _Subject();
      await subject.settle();
      subject.availability.occupied.emitError(Exception('unavailable'));
      await subject.settle();
      expect(subject.state.availability.hasError, isTrue);

      subject.viewModel.retryAvailability();
      await subject.settle();

      expect(subject.state.availability.hasError, isFalse);
      expect(subject.markAt(_friday, _ten), SlotMark.available);
    });

    test('予約枠を選ぶと、選んでいる日時になる', () async {
      final subject = _Subject();
      await subject.settle();

      subject.viewModel.selectSlot(_friday, _ten);
      await subject.settle();

      expect(subject.state.selected, _friday.at(_ten));
      expect(subject.state.startAt, _friday.at(_ten));
      expect(
        subject.container.read(reservationFlowProvider).startAt,
        _friday.at(_ten),
      );
    });

    test('選んだあとに埋まった日時は、選んでいないことにする', () async {
      final subject = _Subject();
      await subject.settle();
      subject.viewModel.selectSlot(_friday, _ten);

      subject.availability.book(_friday.at(_ten), 60);
      await subject.settle();

      expect(subject.state.selected, isNull);
      expect(subject.state.startAt, _friday.at(_ten));
    });

    test('空き枠が読み込み中・失敗のときは、選んでいないことにする', () async {
      final subject = _Subject();
      await subject.settle();
      subject.viewModel.selectSlot(_friday, _ten);
      await subject.settle();

      subject.availability.occupied.emitError(Exception('unavailable'));
      await subject.settle();

      expect(subject.state.selected, isNull);
    });
  });

  group('時刻で変わる表示', () {
    test('当日予約の締切の前は今日の予約枠を選べ、締切を過ぎたら選べなくなる', () {
      fakeAsync((async) {
        // 当日予約は、開始の 1 時間前まで。11:00 の予約枠の締切は 10:00。
        final subject = _Subject(
          rules: const BookingRules(sameDayCutoffHours: 1),
        );
        _settle(async);
        expect(subject.state.sameDayCutoffHours, 1);
        expect(subject.markAt(_today, _eleven), SlotMark.available);
        // 10:00 の予約枠は、締切（9:00）を過ぎている。
        expect(subject.markAt(_today, _ten), SlotMark.notAccepting);

        // 10:00（11:00 の予約枠の締切）になった。
        subject.clock.current = DateTime.parse('2026-11-12T10:00:00+09:00');
        async.elapse(const Duration(hours: 1));
        _settle(async);

        expect(subject.markAt(_today, _eleven), SlotMark.notAccepting);
        expect(
          subject.markAt(_today, const JstTime(12, 0)),
          SlotMark.available,
        );
      });
    });

    test('当日予約を受け付けないときは、今日の電話の印が、開始時刻を過ぎたら「−」になる', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);
        expect(subject.markAt(_today, _ten), SlotMark.callToBook);

        subject.clock.current = DateTime.parse('2026-11-12T10:00:00+09:00');
        async.elapse(const Duration(hours: 1));
        _settle(async);

        expect(subject.markAt(_today, _ten), SlotMark.notAccepting);
        expect(subject.markAt(_today, _eleven), SlotMark.callToBook);
      });
    });

    test('開いたまま日が変わったら、当日になった日の予約枠は選べなくなる', () {
      fakeAsync((async) {
        // 13 日（金）23:30 には、14 日（土）10:00 を予約できる。
        final subject = _Subject(
          now: DateTime.parse('2026-11-13T23:30:00+09:00'),
        );
        _settle(async);
        const saturday = JstDate(2026, 11, 14);
        expect(subject.markAt(saturday, _ten), SlotMark.available);

        subject.clock.current = DateTime.parse('2026-11-14T00:00:00+09:00');
        async.elapse(const Duration(minutes: 30));
        _settle(async);

        expect(subject.state.period.requireValue.today, saturday);
        expect(subject.markAt(saturday, _ten), SlotMark.callToBook);
      });
    });

    // 内容の確認を開いている間（日時選択の購読が止まっている間）に締切を過ぎ、
    // 上部バーの「戻る」で日時選択に戻ったとき。この経路では、内容の確認は予約できる
    // 期間を求め直させないので、求め直すのはこの仕組みだけになる（PR #228 のレビュー）。
    test('購読が止まっている間に締切を過ぎたら、また購読されたときに、すぐ求め直す', () {
      fakeAsync((async) {
        // 当日予約は、開始の 1 時間前まで。11:00 の予約枠の締切は 10:00。
        final subject = _Subject(
          rules: const BookingRules(sameDayCutoffHours: 1),
        );
        _settle(async);
        expect(subject.markAt(_today, _eleven), SlotMark.available);

        subject.subscription.pause();
        _settle(async);
        // 止まっている間は、タイマーを残さない。
        expect(_refreshTimers(async), isEmpty);
        subject.clock.current = DateTime.parse('2026-11-12T10:30:00+09:00');
        async.elapse(const Duration(hours: 1, minutes: 30));
        _settle(async);

        subject.subscription.resume();
        _settle(async);

        expect(subject.markAt(_today, _eleven), SlotMark.notAccepting);
        expect(
          subject.markAt(_today, const JstTime(12, 0)),
          SlotMark.available,
        );
      });
    });

    group('前面に戻ったとき（refreshIfDayChanged、#274）', () {
      test('日付が変わっていたら、タイマーを待たずに予約できる期間を求め直す', () {
        fakeAsync((async) {
          // 13 日（金）23:30 には、14 日（土）10:00 を予約できる。
          final subject = _Subject(
            now: DateTime.parse('2026-11-13T23:30:00+09:00'),
          );
          _settle(async);
          const saturday = JstDate(2026, 11, 14);
          expect(subject.markAt(saturday, _ten), SlotMark.available);

          // スリープ中にタイマーが進まず、14 日 0:30 になっていた。
          subject.clock.current = DateTime.parse('2026-11-14T00:30:00+09:00');
          subject.viewModel.refreshIfDayChanged();
          _settle(async);

          expect(subject.state.period.requireValue.today, saturday);
          expect(subject.markAt(saturday, _ten), SlotMark.callToBook);
        });
      });

      test('日付が変わっていなければ、表示はそのままで、タイマーだけを今の時刻で仕掛け直す', () {
        fakeAsync((async) {
          // 12 日 20:00。今日の電話の印は、もうない（次に求め直すのは 0:00）。
          final subject = _Subject(
            now: DateTime.parse('2026-11-12T20:00:00+09:00'),
          );
          _settle(async);
          subject.viewModel.selectSlot(_friday, _ten);
          final before = subject.state;
          // 新しい購読を始めていれば、予約の決まりはまだ届かない（読み込み中になる）。
          subject.storeSettings.bookingRules.hold = true;

          // スリープ中にタイマーが進まず、同じ日の 23:00 になっていた。
          subject.clock.current = DateTime.parse('2026-11-12T23:00:00+09:00');
          subject.viewModel.refreshIfDayChanged();
          _settle(async);

          expect(subject.state, before);
          expect(subject.state.selected, _friday.at(_ten));
          expect(
            _refreshTimers(async).single.duration,
            const Duration(hours: 1),
          );
        });
      });

      test('予約できる期間を読めていない（失敗の）ときは、何もしない', () async {
        final subject = _Subject();
        await subject.settle();
        subject.storeSettings.bookingRules.error = Exception('unavailable');
        subject.viewModel.retryBookingRules();
        await subject.settle();
        expect(subject.state.period.hasError, isTrue);

        // 日付が変わっていても、例外にならず、失敗のまま（「再試行」で読み直す）。
        subject.clock.current = DateTime.parse('2026-11-13T00:30:00+09:00');
        subject.viewModel.refreshIfDayChanged();
        await subject.settle();

        expect(subject.state.period.hasError, isTrue);
      });

      test('同じ日でも、スリープの間に当日予約の締切を過ぎていたら、すぐ求め直す', () {
        fakeAsync((async) {
          // 当日予約は、開始の 1 時間前まで。11:00 の予約枠の締切は 10:00。
          final subject = _Subject(
            rules: const BookingRules(sameDayCutoffHours: 1),
          );
          _settle(async);
          expect(subject.markAt(_today, _eleven), SlotMark.available);

          // スリープ中にタイマーが進まず、10:30 になっていた。
          subject.clock.current = DateTime.parse('2026-11-12T10:30:00+09:00');
          subject.viewModel.refreshIfDayChanged();
          _settle(async);

          expect(subject.markAt(_today, _eleven), SlotMark.notAccepting);
          expect(
            subject.markAt(_today, const JstTime(12, 0)),
            SlotMark.available,
          );
        });
      });
    });

    test('画面を閉じたら、求め直すタイマーを残さない', () {
      fakeAsync((async) {
        final subject = _Subject();
        _settle(async);
        expect(_refreshTimers(async), isNotEmpty);

        subject.subscription.close();
        _settle(async);

        expect(_refreshTimers(async), isEmpty);
      });
    });
  });

  group('電話', () {
    test('店舗に電話をかける', () async {
      final subject = _Subject();
      await subject.settle();

      await subject.viewModel.phoneCaller('0120-000-000')();

      expect(subject.urlOpener.opened, [Uri.parse('tel:0120000000')]);
    });
  });
}
