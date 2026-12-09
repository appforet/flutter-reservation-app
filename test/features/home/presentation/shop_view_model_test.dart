// お店の画面の ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、偽物のリポジトリと固定の時計で、表示する値と操作を確かめる。
// 開いたまま日付が変わるときは、固定の時計の時刻を進め、タイマーは fake_async で進める
// （#202 技術的な決定 8）。
//
// お店の画面には書き込みの操作がないので、結果の型・二度呼びは確かめない。
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/url/url_opener.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/home/presentation/shop_view_model.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/fixed_clock.dart';
import '../../../support/recording_logger.dart';
import '../../../support/recording_url_opener.dart';

const _customer = AuthUser(uid: 'c1', isAnonymous: true, displayName: 'ゲスト');

// 今日は 2026-11-12（木）。30 日後は 12 月 12 日（土）。
const _today = JstDate(2026, 11, 12);
const _nov25 = JstDate(2026, 11, 25);
const _dec13 = JstDate(2026, 12, 13);

/// 日本時間 2026-11-12（木）14:00。
final DateTime _now = DateTime.parse('2026-11-12T14:00:00+09:00');

Menu _menu(String id, int minutes) => Menu(
  id: id,
  name: id,
  durationMinutes: minutes,
  priceYen: 1000,
  isPublished: true,
);

/// ViewModel を動かす準備。fake_async で動かすときは、`fakeAsync` の中で作る
/// （外で作ると、タイマーが fake_async の時計で進まない）。
class _Subject {
  _Subject({
    this.audience = ShopAudience.customer,
    FakeMenuRepository? menus,
    FakeStoreSettingsRepository? storeSettings,
    DateTime? now,
  }) : menus = menus ?? FakeMenuRepository(),
       storeSettings = storeSettings ?? FakeStoreSettingsRepository(),
       clock = FixedClock(now ?? _now) {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(
          auth: audience == ShopAudience.customer
              ? FakeAuthRepository(signedInUser: _customer)
              : FakeAuthRepository(),
          menus: this.menus,
          storeSettings: this.storeSettings,
        ),
        clockProvider.overrideWithValue(clock),
        urlOpenerProvider.overrideWithValue(urlOpener),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
    // 画面を開く。画面が開いている間と同じく、購読を続ける（自動で破棄されないように）。
    subscription = container.listen(
      shopViewModelProvider(audience),
      (_, _) {},
    );
  }

  final ShopAudience audience;
  final FakeMenuRepository menus;
  final FakeStoreSettingsRepository storeSettings;
  final FixedClock clock;
  final urlOpener = RecordingUrlOpener();
  final logger = RecordingLogger();
  late final ProviderContainer container;
  late final ProviderSubscription<ShopUiState> subscription;

  ShopUiState get state => container.read(shopViewModelProvider(audience));

  ShopViewModel get viewModel =>
      container.read(shopViewModelProvider(audience).notifier);

  /// 営業時間・休業日・メニュー・予約の決まりが届くまで待つ。
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

/// fake_async の中で、営業時間などが届くまで進める。
void _settle(FakeAsync async) {
  for (var i = 0; i < 10; i++) {
    async.elapse(Duration.zero);
  }
}

/// 表示を求め直すタイマー（Riverpod が破棄のために仕掛ける 0 秒のタイマーを除く）。
Iterable<FakeTimer> _refreshTimers(FakeAsync async) =>
    async.pendingTimers.where((timer) => timer.duration > Duration.zero);

void main() {
  _dayChangeTests();
  _signedOutTests();
  _operationTests();

  group('表示する値（お客さん）', () {
    test('届くまでは、営業時間・臨時休業の部分は読み込み中で、最終受付の注記はない', () {
      final subject = _Subject();

      expect(subject.state.hours.isLoading, isTrue);
      expect(subject.state.lastHours, isNull);
      expect(subject.state.lastReceptionMinutes, isNull);
    });

    test('届いたら、毎週の営業時間と、今日〜30 日後の休業日を早い順に持つ', () async {
      final subject = _Subject(
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {_dec13, _nov25, _today},
        ),
      );
      await subject.settle();

      final hours = subject.state.hours.requireValue;
      expect(hours.hours.groups, isNotEmpty);
      expect(hours.closedDays, [_today, _nov25]);
      expect(subject.state.lastHours, hours);
    });

    test('休業日がないときは、臨時休業は空', () async {
      final subject = _Subject();
      await subject.settle();

      expect(subject.state.hours.requireValue.closedDays, isEmpty);
    });

    test('営業時間か休業日の一方が読み込み中なら、部分ごと読み込み中', () async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.closed.hold = true;
      final subject = _Subject(storeSettings: storeSettings);
      await subject.settle();

      expect(subject.state.hours.isLoading, isTrue);
    });

    test('営業時間か休業日の一方が失敗したら、部分ごと失敗にする（最終受付の注記は残る）', () async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.closed.error = Exception('unavailable');
      final subject = _Subject(
        storeSettings: storeSettings,
        menus: FakeMenuRepository(menus: [_menu('a', 60)]),
      );
      await subject.settle();

      expect(subject.state.hours.hasError, isTrue);
      expect(subject.state.lastReceptionMinutes, 60);
    });

    test('最終受付の注記は、公開中のいちばん短いメニューの所要時間から求める', () async {
      final subject = _Subject(
        menus: FakeMenuRepository(menus: [_menu('a', 90), _menu('b', 60)]),
      );
      await subject.settle();

      expect(subject.state.lastReceptionMinutes, 60);
    });

    test('予約枠の間隔が 60 分のときは、最終受付の注記を出さない（#132）', () async {
      final subject = _Subject(
        menus: FakeMenuRepository(menus: [_menu('a', 60)]),
        storeSettings: FakeStoreSettingsRepository(
          rules: BookingRules.defaults.copyWith(slotIntervalMinutes: 60),
        ),
      );
      await subject.settle();

      expect(subject.state.lastReceptionMinutes, isNull);
    });

    test('メニューか予約の決まりを読めないときは、最終受付の注記を出さない', () async {
      final menus = FakeMenuRepository(menus: [_menu('a', 60)]);
      menus.all.error = Exception('unavailable');
      final subject = _Subject(menus: menus);
      await subject.settle();

      expect(subject.state.lastReceptionMinutes, isNull);
      expect(subject.state.hours.hasValue, isTrue);
    });
  });
}

/// ログインしていない人のお店の画面（`/welcome/shop`、#87 要件 25）。
void _signedOutTests() {
  group('表示する値（ログインしていない人）', () {
    test('メニューと予約の決まりは読まず、最終受付の注記は出さない', () async {
      final subject = _Subject(
        audience: ShopAudience.signedOut,
        menus: FakeMenuRepository(menus: [_menu('a', 60)]),
      );
      await subject.settle();

      expect(subject.state.hours.hasValue, isTrue);
      expect(subject.state.lastReceptionMinutes, isNull);
      expect(subject.menus.all.listenCount, 0);
      expect(subject.storeSettings.bookingRules.listenCount, 0);
    });

    test('一度読めたあとに購読が失敗しても、最後に読めた営業時間を持ち続ける', () async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25});
      final subject = _Subject(
        audience: ShopAudience.signedOut,
        storeSettings: storeSettings,
      );
      await subject.settle();
      final loaded = subject.state.hours.requireValue;

      storeSettings.businessHours.emitError(Exception('permission-denied'));
      await subject.settle();

      expect(subject.state.hours.hasError, isTrue);
      expect(subject.state.lastHours, loaded);
    });

    test('一度も読めずに失敗したときは、最後に読めた営業時間はない', () async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.businessHours.error = Exception('permission-denied');
      final subject = _Subject(
        audience: ShopAudience.signedOut,
        storeSettings: storeSettings,
      );
      await subject.settle();

      expect(subject.state.hours.hasError, isTrue);
      expect(subject.state.lastHours, isNull);
    });
  });
}

/// 操作（再試行・電話する）。
void _operationTests() {
  group('操作', () {
    test('再試行は、営業時間・休業日・予約の決まりを読み直す（メニューは読み直さない）', () async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25});
      storeSettings.businessHours.error = Exception('unavailable');
      storeSettings.bookingRules.error = Exception('unavailable');
      final subject = _Subject(
        storeSettings: storeSettings,
        menus: FakeMenuRepository(menus: [_menu('a', 60)]),
      );
      await subject.settle();
      expect(subject.state.hours.hasError, isTrue);
      expect(subject.state.lastReceptionMinutes, isNull);
      final closedListens = storeSettings.closed.listenCount;
      final menuListens = subject.menus.all.listenCount;

      storeSettings.businessHours.error = null;
      storeSettings.bookingRules.error = null;
      subject.viewModel.retryHours();
      await subject.settle();

      expect(subject.state.hours.requireValue.closedDays, [_nov25]);
      expect(subject.state.lastReceptionMinutes, 60);
      expect(storeSettings.closed.listenCount, greaterThan(closedListens));
      expect(subject.menus.all.listenCount, menuListens);
    });

    test('「電話する」は、tel: の URL でリンクを開く', () async {
      final subject = _Subject();

      await subject.viewModel.callPhone('03-0000-0000');

      expect(subject.urlOpener.opened, [telUri('03-0000-0000')]);
    });

    test('電話をかけるアプリを開けなかったときは、記録だけをする', () async {
      final subject = _Subject()..urlOpener.result = false;

      await subject.viewModel.callPhone('03-0000-0000');

      expect(subject.logger.errors, isNotEmpty);
    });
  });
}

/// 開いたまま日付が変わったとき（#202 テストの方針 1・要件 18）。
void _dayChangeTests() {
  group('開いたまま日付が変わる', () {
    for (final audience in ShopAudience.values) {
      test('休業日の範囲（今日〜今日の 30 日後）を求め直す（${audience.name}）', () {
        fakeAsync((async) {
          // 日本時間 2026-11-12 23:50。範囲は 12 日〜12 月 12 日。
          final subject = _Subject(
            audience: audience,
            storeSettings: FakeStoreSettingsRepository(
              closedDates: {_today, _nov25, _dec13},
            ),
            now: DateTime.parse('2026-11-12T23:50:00+09:00'),
          );
          _settle(async);
          expect(subject.state.hours.requireValue.closedDays, [_today, _nov25]);
          expect(
            _refreshTimers(async).single.duration,
            const Duration(minutes: 10),
          );

          // 0:00 の 1 秒前は、まだ前の日の範囲。
          subject.clock.current = DateTime.parse('2026-11-12T23:59:59+09:00');
          async
            ..elapse(const Duration(minutes: 10) - const Duration(seconds: 1))
            ..elapse(Duration.zero);
          expect(subject.state.hours.requireValue.closedDays, [_today, _nov25]);

          // 日本時間 11-13 0:00。範囲は 13 日〜12 月 13 日になる。
          subject.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
          async.elapse(const Duration(seconds: 1));
          _settle(async);
          expect(subject.state.hours.requireValue.closedDays, [_nov25, _dec13]);
          // 次の日の 0:00 に、また仕掛け直す。
          expect(
            _refreshTimers(async).single.duration,
            const Duration(hours: 24),
          );
        });
      });
    }

    // 見えていないタブの画面は、購読が止まる。止まっている間はタイマーを残さず、
    // また見えたら、止まっている間に過ぎた 0:00 の分を、すぐ求め直す。
    for (final updatedWhilePaused in [false, true]) {
      test(
        '購読が止まっている間に 0:00 を過ぎたら、また購読されたときに範囲を求め直す'
        '${updatedWhilePaused ? '（止まっている間に営業時間が更新されたときも）' : ''}',
        () {
          fakeAsync((async) {
            final storeSettings = FakeStoreSettingsRepository(
              closedDates: {_today, _nov25, _dec13},
            );
            final subject = _Subject(
              storeSettings: storeSettings,
              now: DateTime.parse('2026-11-12T23:50:00+09:00'),
            );
            _settle(async);
            expect(
              subject.state.hours.requireValue.closedDays,
              [_today, _nov25],
            );

            subject.subscription.pause();
            _settle(async);
            expect(_refreshTimers(async), isEmpty);

            subject.clock.current = DateTime.parse(
              '2026-11-13T00:30:00+09:00',
            );
            async.elapse(const Duration(minutes: 40));
            if (updatedWhilePaused) {
              // 今と違う値を流す（同じ値は、Riverpod が == で落とし、build が
              // 走り直さない）。
              storeSettings.businessHours.emit(BusinessHours.allClosed);
            }
            _settle(async);

            subject.subscription.resume();
            _settle(async);
            expect(
              subject.state.hours.requireValue.closedDays,
              [_nov25, _dec13],
            );
            // 止まっている間に流れた営業時間も、出している（build が走り直した）。
            expect(
              subject.state.hours.requireValue.hours.groups,
              updatedWhilePaused ? isEmpty : isNotEmpty,
            );
          });
        },
      );
    }

    test('日付が変わったら、前の日に読めた営業時間は持ち続けない（ログインしていない人）', () {
      fakeAsync((async) {
        final storeSettings = FakeStoreSettingsRepository(
          closedDates: {_today},
        );
        final subject = _Subject(
          audience: ShopAudience.signedOut,
          storeSettings: storeSettings,
          now: DateTime.parse('2026-11-12T23:50:00+09:00'),
        );
        _settle(async);
        expect(subject.state.lastHours?.closedDays, [_today]);

        // 新しい範囲の休業日は、まだ届かない。
        storeSettings.closed.hold = true;
        subject.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
        async.elapse(const Duration(minutes: 10));
        _settle(async);

        expect(subject.state.hours.isLoading, isTrue);
        expect(subject.state.lastHours, isNull);
      });
    });

    group('アプリが前面に戻ったとき（#229）', () {
      test('日付が変わっていたら、タイマーを待たずに範囲を求め直し、次の 0:00 に仕掛け直す', () {
        fakeAsync((async) {
          final subject = _Subject(
            audience: ShopAudience.signedOut,
            storeSettings: FakeStoreSettingsRepository(
              closedDates: {_today, _nov25, _dec13},
            ),
            now: DateTime.parse('2026-11-12T23:50:00+09:00'),
          );
          _settle(async);

          // スリープ中にタイマーが進まず、日本時間 11-13 0:30 になっていた。
          subject.clock.current = DateTime.parse('2026-11-13T00:30:00+09:00');
          subject.viewModel.refreshIfDayChanged();
          _settle(async);

          expect(subject.state.hours.requireValue.closedDays, [_nov25, _dec13]);
          expect(subject.state.lastHours?.closedDays, [_nov25, _dec13]);
          expect(
            _refreshTimers(async).single.duration,
            const Duration(hours: 23, minutes: 30),
          );
        });
      });

      test('日付が変わっていなければ、範囲と最後に読めた営業時間はそのままで、タイマーだけを今の時刻で仕掛け直す', () {
        fakeAsync((async) {
          final storeSettings = FakeStoreSettingsRepository(
            closedDates: {_today, _nov25},
          );
          final subject = _Subject(
            audience: ShopAudience.signedOut,
            storeSettings: storeSettings,
            now: DateTime.parse('2026-11-12T20:00:00+09:00'),
          );
          _settle(async);
          final before = subject.state;
          // 新しい購読を始めていれば、休業日はまだ届かない（読み込み中になる）。
          storeSettings.closed.hold = true;

          // スリープ中にタイマーが進まず、同じ日の 23:00 になっていた。
          subject.clock.current = DateTime.parse('2026-11-12T23:00:00+09:00');
          subject.viewModel.refreshIfDayChanged();
          _settle(async);

          expect(subject.state, before);
          expect(subject.state.lastHours?.closedDays, [_today, _nov25]);
          expect(
            _refreshTimers(async).single.duration,
            const Duration(hours: 1),
          );
        });
      });
    });

    test('画面を閉じたら、タイマーを残さない', () {
      fakeAsync((async) {
        final container = ProviderContainer.test(
          overrides: [
            ...fakeRepositoryOverrides(),
            clockProvider.overrideWithValue(FixedClock(_now)),
          ],
        );
        final subscription = container.listen(
          shopViewModelProvider(ShopAudience.signedOut),
          (_, _) {},
        );
        _settle(async);
        expect(_refreshTimers(async), isNotEmpty);

        subscription.close();
        _settle(async);
        expect(_refreshTimers(async), isEmpty);
      });
    });
  });
}
