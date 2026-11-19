import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/random/random.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/features/auth/domain/auth_repository.dart';
import 'package:reservation_app/features/auth/domain/member_repository.dart';

import 'fake_auth_repository.dart';
import 'fake_member_repository.dart';
import 'recording_logger.dart';
import 'sequence_random.dart';

/// 偽物のリポジトリでアプリ全体を動かすテストの土台。
class AppHarness {
  AppHarness._(
    this.tester,
    this.container,
    this.auth,
    this.members,
    this.logger,
  );

  final WidgetTester tester;
  final ProviderContainer container;
  final FakeAuthRepository auth;
  final FakeMemberRepository members;
  final RecordingLogger logger;

  /// アプリを起動する。
  static Future<AppHarness> pump(
    WidgetTester tester, {
    FakeAuthRepository? auth,
    FakeMemberRepository? members,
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
    final logger = RecordingLogger();
    final container = ProviderContainer.test(
      overrides: [
        authRepositoryProvider.overrideWithValue(authRepository),
        memberRepositoryProvider.overrideWithValue(memberRepository),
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
      tester,
      container,
      authRepository,
      memberRepository,
      logger,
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
