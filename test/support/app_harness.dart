import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/random/random.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/url/url_opener.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:reservation_app/features/auth/data/member_repository.dart';
import 'package:reservation_app/features/auth/presentation/welcome_page.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/profile/data/profile_repository.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';

import 'fake_auth_repository.dart';
import 'fake_availability_repository.dart';
import 'fake_member_repository.dart';
import 'fake_menu_repository.dart';
import 'fake_profile_repository.dart';
import 'fake_reservation_repository.dart';
import 'fake_store_settings_repository.dart';
import 'fixed_clock.dart';
import 'recording_logger.dart';
import 'recording_url_opener.dart';
import 'sequence_random.dart';

/// テストの既定の現在時刻。日本時間 2026-11-12（木）9:00
/// （デザイン案の日時選択と同じ日。表は 13 日（金）〜19 日（木）、16 日（月）は定休日）。
final defaultTestNow = DateTime.utc(2026, 11, 12);

/// すべてのリポジトリを偽物に差し替える上書き（テスト方針 1）。
///
/// 渡さなかったリポジトリも、空の偽物に差し替える。リポジトリのプロバイダーは
/// 自分で Firebase の実装を作るので、差し替え忘れがあると、初期化していない
/// Firebase に触れて失敗する。[ProviderContainer] を自分で作るテストも、これを使う。
List<Override> fakeRepositoryOverrides({
  FakeAuthRepository? auth,
  FakeMemberRepository? members,
  FakeProfileRepository? profiles,
  FakeMenuRepository? menus,
  FakeStoreSettingsRepository? storeSettings,
  FakeAvailabilityRepository? availability,
  FakeReservationRepository? reservations,
}) => [
  authRepositoryProvider.overrideWithValue(auth ?? FakeAuthRepository()),
  memberRepositoryProvider.overrideWithValue(members ?? FakeMemberRepository()),
  profileRepositoryProvider.overrideWithValue(
    profiles ?? FakeProfileRepository(),
  ),
  menuRepositoryProvider.overrideWithValue(menus ?? FakeMenuRepository()),
  storeSettingsRepositoryProvider.overrideWithValue(
    storeSettings ?? FakeStoreSettingsRepository(),
  ),
  availabilityRepositoryProvider.overrideWithValue(
    availability ?? FakeAvailabilityRepository(),
  ),
  reservationRepositoryProvider.overrideWithValue(
    reservations ?? FakeReservationRepository(),
  ),
];

/// 偽物のリポジトリでアプリ全体を動かすテストの土台。
class AppHarness {
  AppHarness._({
    required this.tester,
    required this.container,
    required this.auth,
    required this.members,
    required this.profiles,
    required this.logger,
    required this.menus,
    required this.storeSettings,
    required this.availability,
    required this.reservations,
    required this.clock,
    required this.urlOpener,
  });

  final WidgetTester tester;
  final ProviderContainer container;
  final FakeAuthRepository auth;
  final FakeMemberRepository members;
  final FakeProfileRepository profiles;
  final RecordingLogger logger;
  final FakeMenuRepository menus;
  final FakeStoreSettingsRepository storeSettings;
  final FakeAvailabilityRepository availability;
  final FakeReservationRepository reservations;
  final FixedClock clock;
  final RecordingUrlOpener urlOpener;

  /// アプリを起動する。
  static Future<AppHarness> pump(
    WidgetTester tester, {
    FakeAuthRepository? auth,
    FakeMemberRepository? members,
    FakeProfileRepository? profiles,
    FakeMenuRepository? menus,
    FakeStoreSettingsRepository? storeSettings,
    FakeAvailabilityRepository? availability,
    FakeReservationRepository? reservations,
    DateTime? now,
    double textScale = 1,
    bool useEmulator = false,
    Random? random,
    Size size = const Size(390, 844),
    bool settle = true,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final authRepository = auth ?? FakeAuthRepository();
    final memberRepository = members ?? FakeMemberRepository();
    final profileRepository = profiles ?? FakeProfileRepository();
    final menuRepository = menus ?? FakeMenuRepository();
    final storeSettingsRepository =
        storeSettings ?? FakeStoreSettingsRepository();
    final availabilityRepository = availability ?? FakeAvailabilityRepository();
    // 予約を作ったら、その時間を埋め、キャンセルしたら空ける（本物では、占有の記録が
    // 同じトランザクションで作られ、消される）。
    final reservationRepository = (reservations ?? FakeReservationRepository())
      ..onCreated ??= (reservationId, reservation) {
        availabilityRepository.book(
          reservation.startAt,
          reservation.menu.durationMinutes,
          reservationId: reservationId,
        );
      }
      ..onCancelled ??= availabilityRepository.release;
    final clock = FixedClock(now ?? defaultTestNow);
    final urlOpener = RecordingUrlOpener();
    if (textScale != 1) {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }
    final logger = RecordingLogger();
    final container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(
          auth: authRepository,
          members: memberRepository,
          profiles: profileRepository,
          menus: menuRepository,
          storeSettings: storeSettingsRepository,
          availability: availabilityRepository,
          reservations: reservationRepository,
        ),
        clockProvider.overrideWithValue(clock),
        urlOpenerProvider.overrideWithValue(urlOpener),
        appEnvironmentProvider.overrideWithValue(
          AppEnvironment(useEmulator: useEmulator),
        ),
        randomProvider.overrideWithValue(random ?? SequenceRandom([0])),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const App()),
    );
    if (settle) await tester.pumpAndSettle();
    return AppHarness._(
      tester: tester,
      container: container,
      auth: authRepository,
      members: memberRepository,
      profiles: profileRepository,
      logger: logger,
      menus: menuRepository,
      storeSettings: storeSettingsRepository,
      availability: availabilityRepository,
      reservations: reservationRepository,
      clock: clock,
      urlOpener: urlOpener,
    );
  }

  GoRouter get router => container.read(appRouterProvider);

  /// いまの画面の URL。
  String get location => router.state.uri.path;

  /// URL を直接開く（ブラウザのアドレス欄に入れたときと同じ）。
  Future<void> open(String location) async {
    router.go(location);
    await tester.pumpAndSettle();
  }

  /// ようこそ（ログインしていない人の最初の画面）の「ログイン」で、ログイン画面を開く。
  Future<void> openLogin() => tap(WelcomeKeys.login);

  /// ようこその「アカウントを作成」で、新規登録の画面を開く。
  Future<void> openSignup() => tap(WelcomeKeys.signup);

  Future<void> tap(Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  Future<void> enterText(Key key, String text) async {
    await tester.enterText(find.byKey(key), text);
    await tester.pump();
  }
}
