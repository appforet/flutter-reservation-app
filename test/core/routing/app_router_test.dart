import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/widgets/app_tab_bar.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';
import 'package:reservation_app/features/auth/presentation/welcome_page.dart';
import 'package:reservation_app/features/home/presentation/shop_page.dart';
import 'package:reservation_app/features/reservation/presentation/my_page.dart';

import '../../support/app_harness.dart';
import '../../support/fake_auth_repository.dart';
import '../../support/fake_member_repository.dart';

const _customer = AuthUser(
  uid: 'c1',
  isAnonymous: false,
  email: 'c@example.com',
);
const _staff = AuthUser(
  uid: 'demo-staff',
  isAnonymous: false,
  email: 'demo-staff@example.com',
);

void main() {
  group('ログイン済みで起動したとき', () {
    testWidgets('お客さんは /home に進む', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
      );

      expect(app.location, '/home');
      expect(find.byKey(AppPageKeys.of('/home')), findsOneWidget);
    });

    testWidgets('スタッフは管理者のホーム（/staff/home）に進む', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _staff),
      );

      expect(app.location, '/staff/home');
      expect(find.byKey(AppPageKeys.of('/staff/home')), findsOneWidget);
    });

    testWidgets('起動時の確認でアカウントがなくなっていたら、ログアウトしてようこそに移る', (
      tester,
    ) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer)
          ..reloadError = const SessionExpiredException(),
      );

      expect(app.auth.calls, ['reload', 'signOut']);
      expect(app.location, '/welcome');
      expect(find.byType(WelcomePage), findsOneWidget);
    });
  });

  testWidgets('役割の読み込みが終わるまでは進行表示を出し、行き先を決めない', (tester) async {
    final members = FakeMemberRepository()..holdRoles = true;
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _staff),
      members: members,
      settle: false,
    );
    await tester.pump();

    expect(find.byKey(SessionGateKeys.loading), findsOneWidget);
    expect(find.byKey(AppPageKeys.of('/home')), findsNothing);
    expect(find.byType(WelcomePage), findsNothing);

    members.releaseRoles();
    await tester.pumpAndSettle();
    expect(find.byKey(SessionGateKeys.loading), findsNothing);
    expect(app.location, '/staff/home');
  });

  testWidgets('役割の読み込みに失敗したら「読み込めませんでした」と再試行を出し、再試行で読み直す', (
    tester,
  ) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _customer),
    );
    app.members.emitError('c1', const AuthNetworkException());
    await tester.pumpAndSettle();

    expect(find.text('読み込めませんでした'), findsOneWidget);

    await app.tap(SessionGateKeys.retry);

    expect(app.members.watchedUids, ['c1', 'c1']);
    expect(app.location, '/home');
    expect(find.text('読み込めませんでした'), findsNothing);
  });

  testWidgets('再試行で読み直している間は、進行表示を出す', (tester) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _customer),
    );
    app.members.emitError('c1', const AuthNetworkException());
    await tester.pumpAndSettle();
    app.members.holdRoles = true;

    await tester.tap(find.byKey(SessionGateKeys.retry));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(SessionGateKeys.loading), findsOneWidget);
    expect(find.text('読み込めませんでした'), findsNothing);

    app.members.releaseRoles();
    await tester.pumpAndSettle();
    expect(app.location, '/home');
  });

  testWidgets('ログイン状態の読み込みに失敗したときも、再試行で読み直す', (tester) async {
    final auth = FakeAuthRepository(signedInUser: _customer)
      ..watchUserError = const AuthNetworkException();
    final app = await AppHarness.pump(tester, auth: auth);

    expect(find.text('読み込めませんでした'), findsOneWidget);

    auth.watchUserError = null;
    await app.tap(SessionGateKeys.retry);

    expect(app.location, '/home');
  });

  group('要件 66 の振り分け（すべての URL）', () {
    const customerPaths = [
      '/home',
      '/reserve',
      '/reserve/datetime',
      '/reserve/confirm',
      '/reserve/complete',
      '/shop',
      '/mypage',
      '/mypage/reservations/r1',
    ];
    const staffPaths = [
      '/staff/home',
      '/staff/reservations',
      '/staff/schedule',
      '/staff/menus',
      '/staff/menus/new',
      '/staff/menus/m1',
    ];
    // 古い URL と、置き換える新しい URL（技術的な決定 5）。
    const legacyPaths = {
      '/staff/settings': '/staff/schedule',
      '/staff/settings/hours': '/staff/schedule',
      '/staff/settings/closed-days': '/staff/schedule',
      '/staff/settings/menus': '/staff/menus',
      '/staff/settings/menus/new': '/staff/menus/new',
      '/staff/settings/menus/m1': '/staff/menus/m1',
    };
    const unknownPaths = [
      '/',
      '/nowhere',
      '/home/extra',
      '/shop/extra',
      '/staff',
      '/staff/menus/m1/extra',
      '/staff/settings/menus/m1/extra',
      '/mypage/reservations',
      '/mypage/reservations/r1/extra',
    ];

    group('ログインしていない人は', () {
      testWidgets('起動すると、ようこそが開く（#87 要件 15）', (tester) async {
        final app = await AppHarness.pump(tester);

        expect(app.location, '/welcome');
        expect(find.byType(WelcomePage), findsOneWidget);
      });

      for (final useEmulator in [true, false]) {
        for (final path in ['/welcome', '/welcome/shop', '/login', '/signup']) {
          testWidgets(
            '$path を開ける（${useEmulator ? 'エミュレータのビルド' : '公開デモのビルド'}）',
            (tester) async {
              final app = await AppHarness.pump(
                tester,
                useEmulator: useEmulator,
              );

              await app.open(path);

              expect(app.location, path);
            },
          );
        }
      }

      for (final path in [...customerPaths, ...staffPaths, ...unknownPaths]) {
        testWidgets('$path を開くとようこそに移る', (tester) async {
          final app = await AppHarness.pump(tester, useEmulator: true);

          await app.open(path);

          expect(app.location, '/welcome');
        });
      }

      for (final path in legacyPaths.keys) {
        testWidgets('古い $path を開くと、置き換えたあと、ようこそに移る', (tester) async {
          final app = await AppHarness.pump(tester);

          await app.open(path);

          expect(app.location, '/welcome');
        });
      }

      testWidgets('古い /reservations を開くと、/mypage に置き換えたあと、ようこそに移る', (
        tester,
      ) async {
        final app = await AppHarness.pump(tester);

        await app.open('/reservations');

        expect(app.location, '/welcome');
      });

      testWidgets('ログインすると、開こうとしていた URL ではなく最初の画面に進む', (tester) async {
        final app = await AppHarness.pump(tester);
        await app.open('/staff/settings/hours');

        await app.openLogin();
        await app.tap(LoginPage.tryAsStaffKey);

        expect(app.location, '/staff/home');
      });
    });

    group('お客さんは', () {
      // 予約の流れの 2〜4 は、URL から直接開くとメニュー選択に戻る（要件 67）。
      // 開けることは test/features/reservation/presentation/ の流れのテストで確かめる。
      const reserveFlowPaths = [
        '/reserve/datetime',
        '/reserve/confirm',
        '/reserve/complete',
      ];
      for (final path in reserveFlowPaths) {
        testWidgets('$path を URL から直接開くと /reserve に移る', (tester) async {
          final app = await AppHarness.pump(
            tester,
            auth: FakeAuthRepository(signedInUser: _customer),
          );

          await app.open(path);

          expect(app.location, '/reserve');
          expect(find.byKey(AppPageKeys.of('/reserve')), findsOneWidget);
        });
      }

      for (final path in customerPaths.where(
        (path) => !reserveFlowPaths.contains(path),
      )) {
        testWidgets('$path を開ける', (tester) async {
          final app = await AppHarness.pump(
            tester,
            auth: FakeAuthRepository(signedInUser: _customer),
          );

          await app.open(path);

          expect(app.location, path);
          expect(find.byKey(AppPageKeys.of(path)), findsOneWidget);
        });
      }

      testWidgets('古い /reservations を開くと /mypage に移る', (tester) async {
        final app = await AppHarness.pump(
          tester,
          auth: FakeAuthRepository(signedInUser: _customer),
        );

        await app.open('/reservations');

        expect(app.location, '/mypage');
        expect(find.byKey(AppPageKeys.of('/mypage')), findsOneWidget);
      });

      for (final path in [
        '/welcome',
        '/welcome/shop',
        '/login',
        '/signup',
        ...staffPaths,
        ...legacyPaths.keys,
        ...unknownPaths,
      ]) {
        testWidgets('$path を開くと /home に移る', (tester) async {
          final app = await AppHarness.pump(
            tester,
            auth: FakeAuthRepository(signedInUser: _customer),
            useEmulator: true,
          );
          await app.open('/mypage');

          await app.open(path);

          expect(app.location, '/home');
        });
      }
    });

    group('スタッフは', () {
      for (final path in staffPaths) {
        testWidgets('$path を開ける', (tester) async {
          final app = await AppHarness.pump(
            tester,
            auth: FakeAuthRepository(signedInUser: _staff),
          );

          await app.open(path);

          expect(app.location, path);
          expect(find.byKey(AppPageKeys.of(path)), findsOneWidget);
        });
      }

      for (final MapEntry(key: path, value: location) in legacyPaths.entries) {
        testWidgets('古い $path を開くと $location に移る', (tester) async {
          final app = await AppHarness.pump(
            tester,
            auth: FakeAuthRepository(signedInUser: _staff),
          );

          await app.open(path);

          expect(app.location, location);
          expect(find.byKey(AppPageKeys.of(location)), findsOneWidget);
        });
      }

      for (final path in [
        '/welcome',
        '/welcome/shop',
        '/login',
        '/signup',
        ...customerPaths,
        ...unknownPaths,
        '/reservations',
      ]) {
        testWidgets('$path を開くと管理者のホーム（/staff/home）に移る', (tester) async {
          final app = await AppHarness.pump(
            tester,
            auth: FakeAuthRepository(signedInUser: _staff),
            useEmulator: true,
          );
          await app.open('/staff/schedule');

          await app.open(path);

          expect(app.location, '/staff/home');
        });
      }
    });
  });

  testWidgets('スタッフが /reserve?menuId=... を開くと /staff/home に移る', (
    tester,
  ) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _staff),
    );
    await app.open('/staff/schedule');

    await app.open('/reserve?menuId=zenshin-60');

    expect(app.location, '/staff/home');
  });

  group('認証の失効', () {
    testWidgets('ログインの状態がなくなったら、ようこそに戻る', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
      );

      app.auth.emit(null);
      await tester.pumpAndSettle();

      expect(app.location, '/welcome');
      // 操作の途中ではないので、D-11 のダイアログは出さない（#87 要件 36）。
      expect(find.byType(SessionExpiredDialog), findsNothing);
    });

    testWidgets('役割の購読が認証の失効で失敗したら、ダイアログを出さずにログアウトしてようこそに戻る', (
      tester,
    ) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _staff),
      );

      app.members.emitError('demo-staff', const SessionExpiredException());
      await tester.pumpAndSettle();

      expect(app.auth.calls.last, 'signOut');
      expect(app.location, '/welcome');
      expect(find.byType(SessionExpiredDialog), findsNothing);
    });
  });

  group('D-11 の「ログイン画面へ」でログアウトしたとき（#87 要件 36）', () {
    testWidgets('ようこそではなく、ログイン画面に移る。ログイン画面の戻るで、ようこそに移る', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
      );

      await app.container
          .read(authServiceProvider)
          .signOutAfterSessionExpired();
      await tester.pumpAndSettle();

      expect(app.location, '/login');
      expect(find.byType(LoginPage), findsOneWidget);

      await app.tap(LoginPage.backKey);

      expect(app.location, '/welcome');
    });

    testWidgets('もう一度ログインしたあとのふつうのログアウトでは、ようこそに戻る', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
      );
      await app.container
          .read(authServiceProvider)
          .signOutAfterSessionExpired();
      await tester.pumpAndSettle();
      await app.tap(LoginPage.tryAsCustomerKey);
      expect(app.location, '/home');

      app.auth.emit(null);
      await tester.pumpAndSettle();

      expect(app.location, '/welcome');
    });

    testWidgets('ログアウトに失敗したら、移り先をようこそに戻しておく', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer)
          ..signOutError = const AuthNetworkException(),
      );

      await expectLater(
        app.container.read(authServiceProvider).signOutAfterSessionExpired(),
        throwsA(isA<AuthNetworkException>()),
      );
      app.auth.emit(null);
      await tester.pumpAndSettle();

      expect(app.location, '/welcome');
    });
  });

  group('下部タブ', () {
    testWidgets('お客さんは左から「ホーム」「予約する」「お店」「マイページ」で、それぞれの URL に移る', (
      tester,
    ) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
      );
      final tabs = [
        AppTabKeys.customerHome,
        AppTabKeys.customerReserve,
        AppTabKeys.customerShop,
        AppTabKeys.customerMypage,
      ];

      final labels = [
        for (final key in tabs) _tabLabel(tester, key),
      ];
      expect(labels, ['ホーム', '予約する', 'お店', 'マイページ']);
      final xs = [for (final key in tabs) tester.getCenter(find.byKey(key)).dx];
      expect(xs, orderedEquals([...xs]..sort()));

      await app.tap(AppTabKeys.customerReserve);
      expect(app.location, '/reserve');
      await app.tap(AppTabKeys.customerShop);
      expect(app.location, '/shop');
      expect(find.byType(ShopPage), findsOneWidget);
      await app.tap(AppTabKeys.customerMypage);
      expect(app.location, '/mypage');
      await app.tap(AppTabKeys.customerHome);
      expect(app.location, '/home');
    });

    testWidgets('スタッフは「ホーム」「予約」「メニュー」「店舗」で、それぞれの URL に移る（#87 要件 9・10）', (
      tester,
    ) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _staff),
      );

      const tabs = [
        AppTabKeys.staffHome,
        AppTabKeys.staffReservations,
        AppTabKeys.staffMenus,
        AppTabKeys.staffSchedule,
      ];
      final labels = [for (final key in tabs) _tabLabel(tester, key)];
      expect(labels, ['ホーム', '予約', 'メニュー', '店舗']);
      final xs = [for (final key in tabs) tester.getCenter(find.byKey(key)).dx];
      expect(xs, orderedEquals([...xs]..sort()));
      expect(tester.widget<AppTabBar>(find.byType(AppTabBar)).selectedIndex, 0);

      await app.tap(AppTabKeys.staffReservations);
      expect(app.location, '/staff/reservations');
      await app.tap(AppTabKeys.staffMenus);
      expect(app.location, '/staff/menus');
      // 店舗のタブは、お店情報の編集を作るまで、営業時間・予約枠を開く（要件 10）。
      await app.tap(AppTabKeys.staffSchedule);
      expect(app.location, '/staff/schedule');
      await app.tap(AppTabKeys.staffHome);
      expect(app.location, '/staff/home');
    });

    testWidgets('予約詳細でも下部タブを出し、「マイページ」を選んだ状態にする', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
      );

      await app.open('/mypage/reservations/r1');

      final bar = tester.widget<AppTabBar>(find.byType(AppTabBar));
      expect(bar.selectedIndex, 3);
    });

    for (final (path, index) in [
      ('/staff/reservations', 1),
      ('/staff/menus', 2),
      ('/staff/menus/new', 2),
      ('/staff/menus/m1', 2),
      ('/staff/schedule', 3),
    ]) {
      testWidgets('$path では、下部タブの $index 番目を選んだ状態にする', (tester) async {
        final app = await AppHarness.pump(
          tester,
          auth: FakeAuthRepository(signedInUser: _staff),
        );

        await app.open(path);

        final bar = tester.widget<AppTabBar>(find.byType(AppTabBar));
        expect(bar.selectedIndex, index);
      });
    }
  });

  // ブラウザの「戻る」で、今は開けない画面の履歴に戻すと、振り分けが移す。このとき
  // 履歴に新しい項目を足すと、「戻る」のたびに同じ項目に戻っては移されて、その前の
  // ページに戻れなくなる。移すときは、戻した項目と置き換える（#255。予約の流れは #247）。
  group('ブラウザの「戻る」で、開けない画面の履歴に戻したとき（#255）', () {
    /// いまの画面で、ブラウザの履歴に残るもの（URL と、画面の重なり）。
    RouteInformation historyEntry(AppHarness app) =>
        app.router.routeInformationParser.restoreRouteInformation(
          app.router.routerDelegate.currentConfiguration,
        )!;

    /// これから、ブラウザの履歴に書かれるもの。
    List<Map<Object?, Object?>> recordHistoryWrites(WidgetTester tester) {
      final writes = <Map<Object?, Object?>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.navigation,
        (call) async {
          if (call.method == 'routeInformationUpdated') {
            writes.add(call.arguments as Map<Object?, Object?>);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.navigation,
          null,
        ),
      );
      return writes;
    }

    /// ブラウザの「戻る」で、履歴の [entry] に戻す。
    Future<void> browserBack(AppHarness app, RouteInformation entry) async {
      await app.router.routeInformationProvider.didPushRouteInformation(entry);
      await app.tester.pumpAndSettle();
    }

    /// お客さんでマイページを開いてログアウトし、マイページの履歴を返す。
    Future<(AppHarness, RouteInformation)> logOutFromMyPage(
      WidgetTester tester,
    ) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
      );
      await app.open('/mypage');
      final mypage = historyEntry(app);
      await app.tap(MyPageKeys.logout);
      await app.tap(LogoutDialog.confirmKey);
      expect(app.location, '/welcome');
      return (app, mypage);
    }

    testWidgets('ログアウトのあと、お客さんの画面の履歴に戻すと、ようこそに移り、'
        '履歴には足さずに置き換える', (tester) async {
      final (app, mypage) = await logOutFromMyPage(tester);

      // 2 回目は、すでにようこそにいて、画面は変わらない。
      for (var i = 0; i < 2; i++) {
        final writes = recordHistoryWrites(tester);
        await browserBack(app, mypage);
        expect(app.location, '/welcome');
        expect(find.byType(WelcomePage), findsOneWidget);
        expect(writes, isNotEmpty);
        expect(writes.last['uri'], '/welcome');
        expect(
          writes.map((write) => write['replace']),
          everyElement(isTrue),
        );
      }
    });

    testWidgets('ログインのあと、ログイン画面の履歴に戻すと、ホームに移り、'
        '履歴には足さずに置き換える', (tester) async {
      final app = await AppHarness.pump(tester);
      await app.openLogin();
      final login = historyEntry(app);
      await app.tap(LoginPage.tryAsCustomerKey);
      expect(app.location, '/home');

      final writes = recordHistoryWrites(tester);
      await browserBack(app, login);

      expect(app.location, '/home');
      expect(find.byType(LoginPage), findsNothing);
      expect(writes, isNotEmpty);
      expect(writes.last['uri'], '/home');
      expect(writes.map((write) => write['replace']), everyElement(isTrue));
    });

    // ログインの読み込み中は、アプリの外枠が画面（Router ごと）を外すので、振り分けの
    // 時点では、置き換えを指示する相手がまだない。画面ができたあと、履歴に書く前に
    // 指示する。
    testWidgets('役割の読み込みに時間がかかっても、ログインで移るときは、ログイン画面の'
        '項目と置き換える', (tester) async {
      final app = await AppHarness.pump(tester);
      await app.openLogin();
      app.members.holdRoles = true;
      final writes = recordHistoryWrites(tester);

      // 読み込み中は進行表示が回り続けるので、落ち着くまでは待たない。
      await tester.tap(find.byKey(LoginPage.tryAsCustomerKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(SessionGateKeys.loading), findsOneWidget);
      app.members.releaseRoles();
      await tester.pumpAndSettle();

      expect(app.location, '/home');
      expect(writes, isNotEmpty);
      expect(writes.last['uri'], '/home');
      expect(writes.map((write) => write['replace']), everyElement(isTrue));

      // 描いたあとに出した指示が残って、次のふつうの移動まで置き換えにしない。
      writes.clear();
      await app.tap(AppTabKeys.customerMypage);
      expect(app.location, '/mypage');
      expect(writes.last['uri'], '/mypage');
      expect(writes.last['replace'], isFalse);
    });

    // 置き換えの指示（Router.neglect）は、次に履歴へ書くときまで残る。画面が
    // 変わらないとき（すでにようこそにいるとき）に指示が残って、関係のない次の
    // 移動まで置き換えにしないことを確かめる。
    testWidgets('開けない履歴に戻したあとの、ふつうの移動は、履歴に足す', (tester) async {
      final (app, mypage) = await logOutFromMyPage(tester);
      await browserBack(app, mypage);
      await browserBack(app, mypage);

      final writes = recordHistoryWrites(tester);
      // ログイン画面は、ようこその上に積んで開く（URL はようこそのまま）。
      await app.tap(WelcomeKeys.login);

      expect(find.byType(LoginPage), findsOneWidget);
      expect(writes, isNotEmpty);
      expect(writes.last['replace'], isFalse);
    });
  });
}

/// 下部タブ [key] の名前。
String? _tabLabel(WidgetTester tester, Key key) => tester
    .widget<Text>(
      find.descendant(of: find.byKey(key), matching: find.byType(Text)),
    )
    .data;
