import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/presentation/demo_staff_notice.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/signup_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/sequence_random.dart';

const _signupClosed = 'このデモでは新規登録を受け付けていません。下のボタンからお試しください';

void main() {
  testWidgets('上から順に、店舗名・入力欄とログイン・「デモ」・案内文・お試しのボタンを並べる', (
    tester,
  ) async {
    await AppHarness.pump(tester);

    final order = [
      find.text('ななかまど整体'),
      find.byKey(LoginPage.emailFieldKey),
      find.byKey(LoginPage.passwordFieldKey),
      find.byKey(LoginPage.loginButtonKey),
      find.text('デモ'),
      find.text(_signupClosed),
      find.byKey(LoginPage.tryAsCustomerKey),
      find.byKey(LoginPage.tryAsStaffKey),
    ];
    final ys = [for (final finder in order) tester.getCenter(finder).dy];
    expect(ys, orderedEquals([...ys]..sort()));
    expect(find.text('メールアドレス'), findsOneWidget);
    expect(find.text('パスワード'), findsOneWidget);
    expect(find.text('ログイン'), findsOneWidget);
    expect(find.text('お客さんとして試す'), findsOneWidget);
    expect(find.text('スタッフとして試す'), findsOneWidget);
    // ログイン画面には上部バーを置かない。
    expect(find.byType(AppBar), findsNothing);
  });

  group('新規登録の入口', () {
    testWidgets('USE_EMULATOR が false のときは入口がなく、案内文を出す', (tester) async {
      await AppHarness.pump(tester);

      expect(find.byKey(LoginPage.signupEntryKey), findsNothing);
      expect(find.text(_signupClosed), findsOneWidget);
    });

    testWidgets('USE_EMULATOR が true のときは入口を出し、案内文を出さない', (tester) async {
      final app = await AppHarness.pump(tester, useEmulator: true);

      expect(find.text(_signupClosed), findsNothing);
      await app.tap(LoginPage.signupEntryKey);
      expect(app.location, '/signup');
      expect(find.byType(SignupPage), findsOneWidget);
    });

    testWidgets('USE_EMULATOR が false のときは /signup を開いてもログイン画面に移る', (
      tester,
    ) async {
      final app = await AppHarness.pump(tester);

      await app.open('/signup');

      expect(app.location, '/login');
    });
  });

  group('メールアドレスとパスワードのログイン', () {
    testWidgets('成功すると、お客さんは /home に進む', (tester) async {
      final auth = FakeAuthRepository()
        ..accounts['hanako@example.com'] = 'password'
        ..uidsByEmail['hanako@example.com'] = 'hanako';
      final app = await AppHarness.pump(tester, auth: auth);

      await app.enterText(LoginPage.emailFieldKey, 'hanako@example.com');
      await app.enterText(LoginPage.passwordFieldKey, 'password');
      await app.tap(LoginPage.loginButtonKey);

      expect(auth.calls, ['signIn:hanako@example.com']);
      expect(app.location, '/home');
    });

    testWidgets('失敗すると「メールアドレスまたはパスワードが違います」を入力欄の下に出す', (tester) async {
      final app = await AppHarness.pump(tester);

      await app.enterText(LoginPage.emailFieldKey, 'hanako@example.com');
      await app.enterText(LoginPage.passwordFieldKey, 'wrong');
      await app.tap(LoginPage.loginButtonKey);

      expect(app.location, '/login');
      final message = find.text('メールアドレスまたはパスワードが違います');
      expect(message, findsOneWidget);
      expect(
        tester.getTopLeft(message).dy,
        greaterThan(
          tester.getBottomLeft(find.byKey(LoginPage.emailFieldKey)).dy,
        ),
      );
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('入力が空なら、送らずに「メールアドレスまたはパスワードが違います」を出す', (tester) async {
      final app = await AppHarness.pump(tester);

      await app.enterText(LoginPage.emailFieldKey, '  ');
      await app.tap(LoginPage.loginButtonKey);

      expect(app.auth.calls, isEmpty);
      expect(find.text('メールアドレスまたはパスワードが違います'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('続けて失敗して一時的にロックされたら、画面下部に「しばらく時間をおいて…」を出す', (
      tester,
    ) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository()
          ..nextError = const TooManyRequestsException(),
      );

      await app.enterText(LoginPage.emailFieldKey, 'hanako@example.com');
      await app.enterText(LoginPage.passwordFieldKey, 'wrong');
      await app.tap(LoginPage.loginButtonKey);

      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('しばらく時間をおいてから、もう一度お試しください'),
        ),
        findsOneWidget,
      );
      expect(find.text('メールアドレスまたはパスワードが違います'), findsNothing);
    });

    testWidgets('通信の失敗は、画面下部に「保存できませんでした…」を出す', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository()..nextError = const AuthNetworkException(),
      );

      await app.enterText(LoginPage.emailFieldKey, 'hanako@example.com');
      await app.enterText(LoginPage.passwordFieldKey, 'password');
      await app.tap(LoginPage.loginButtonKey);

      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('保存できませんでした。通信状況を確認して、もう一度お試しください'),
        ),
        findsOneWidget,
      );
      expect(find.text('メールアドレスまたはパスワードが違います'), findsNothing);
    });

    testWidgets('失敗の通知が出ている間にログインし直して進んでも、通知を持ち込まない（#53）', (
      tester,
    ) async {
      final auth = FakeAuthRepository()
        ..accounts['hanako@example.com'] = 'password'
        ..uidsByEmail['hanako@example.com'] = 'hanako'
        ..nextError = const AuthNetworkException();
      final app = await AppHarness.pump(tester, auth: auth);

      await app.enterText(LoginPage.emailFieldKey, 'hanako@example.com');
      await app.enterText(LoginPage.passwordFieldKey, 'password');
      await app.tap(LoginPage.loginButtonKey);
      expect(find.byType(SnackBar), findsOneWidget);

      await app.tap(LoginPage.loginButtonKey);

      expect(app.location, '/home');
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('処理中はどのボタンも押せず、二度押しでログインが 1 回しか呼ばれない', (tester) async {
      final auth = FakeAuthRepository()..gate = Completer<void>();
      final app = await AppHarness.pump(tester, auth: auth);

      await app.enterText(LoginPage.emailFieldKey, 'hanako@example.com');
      await app.enterText(LoginPage.passwordFieldKey, 'wrong');
      await tester.tap(find.byKey(LoginPage.loginButtonKey));
      await tester.pump();
      await tester.tap(find.byKey(LoginPage.loginButtonKey));
      await tester.pump();

      for (final key in [
        LoginPage.loginButtonKey,
        LoginPage.tryAsCustomerKey,
        LoginPage.tryAsStaffKey,
      ]) {
        final button = tester.widget<ButtonStyleButton>(
          find.descendant(
            of: find.byKey(key),
            matching: find.bySubtype<ButtonStyleButton>(),
            matchRoot: true,
          ),
        );
        expect(button.onPressed, isNull);
      }
      expect(auth.calls, hasLength(1));

      auth.gate!.complete();
      await tester.pumpAndSettle();
      expect(app.location, '/login');
    });
  });

  group('お試しのボタン', () {
    testWidgets('「お客さんとして試す」で、ゲスト- と 4 桁の英数字のお名前の匿名アカウントでログインし、/home に進む', (
      tester,
    ) async {
      final app = await AppHarness.pump(
        tester,
        random: SequenceRandom([0, 27, 1, 28]),
      );

      await app.tap(LoginPage.tryAsCustomerKey);

      expect(app.auth.calls, ['signInAnonymously:ゲスト-A1B2']);
      expect(app.auth.currentUser!.isAnonymous, isTrue);
      expect(app.auth.currentUser!.displayName, 'ゲスト-A1B2');
      expect(app.location, '/home');
    });

    testWidgets(
      '「スタッフとして試す」で、入力なしでデモ用スタッフアカウントにログインし、/staff/reservations に進む',
      (
        tester,
      ) async {
        final app = await AppHarness.pump(tester);

        await app.tap(LoginPage.tryAsStaffKey);

        expect(app.auth.calls, ['signIn:demo-staff@example.com']);
        expect(app.location, '/staff/reservations');
      },
    );

    testWidgets('デモ用スタッフアカウントのパスワードが変えられていたら、画面下部に失敗を出す', (
      tester,
    ) async {
      final auth = FakeAuthRepository()
        ..accounts['demo-staff@example.com'] = 'changed';
      final app = await AppHarness.pump(tester, auth: auth);

      await app.tap(LoginPage.tryAsStaffKey);

      expect(app.location, '/login');
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('メールアドレスまたはパスワードが違います'),
        ),
        findsOneWidget,
      );
    });
  });

  group('デモ用スタッフの案内', () {
    const notice = 'デモ用の共用アカウントです。他の方が変更した設定が反映されることがあります';

    testWidgets('デモ用スタッフアカウントの間は、どの画面でも上部バーの上にイエローの帯で出す', (
      tester,
    ) async {
      final app = await AppHarness.pump(tester);
      await app.tap(LoginPage.tryAsStaffKey);

      for (final path in [
        '/staff/reservations',
        '/staff/settings',
        '/staff/menus/m1',
      ]) {
        await app.open(path);
        expect(find.text(notice), findsOneWidget);
        final band = find.byKey(DemoStaffNoticeFrame.noticeKey);
        expect(
          tester.getBottomLeft(band).dy,
          lessThanOrEqualTo(
            tester
                .getTopLeft(
                  // 作り直した画面は AppTopBar、まだの画面は AppBar を使う。
                  find
                      .byWidgetPredicate((w) => w is AppBar || w is AppTopBar)
                      .last,
                )
                .dy,
          ),
        );
        final context = tester.element(band);
        expect(
          tester.widget<Material>(band).color,
          Theme.of(context).colorScheme.tertiaryContainer,
        );
      }
    });

    testWidgets('他のアカウントでは出さない', (tester) async {
      final auth = FakeAuthRepository()
        ..accounts['staff2@example.com'] = 'password'
        ..uidsByEmail['staff2@example.com'] = 'demo-staff';
      final app = await AppHarness.pump(tester, auth: auth);

      await app.enterText(LoginPage.emailFieldKey, 'staff2@example.com');
      await app.enterText(LoginPage.passwordFieldKey, 'password');
      await app.tap(LoginPage.loginButtonKey);

      expect(app.location, '/staff/reservations');
      expect(find.text(notice), findsNothing);
    });

    testWidgets('ログアウトすると消える', (tester) async {
      final app = await AppHarness.pump(tester);
      await app.tap(LoginPage.tryAsStaffKey);

      await app.auth.signOut();
      await tester.pumpAndSettle();

      expect(find.text(notice), findsNothing);
    });

    testWidgets('帯が消えても、画面の木の形は変えない（Router を作り直さない）', (tester) async {
      final app = await AppHarness.pump(tester);
      await app.tap(LoginPage.tryAsStaffKey);
      final router = find.byWidgetPredicate((widget) => widget is Router);
      final before = tester.element(router);

      await app.auth.signOut();
      await tester.pumpAndSettle();

      expect(app.location, '/login');
      expect(tester.element(router), same(before));
    });
  });
}
