import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/presentation/demo_staff_notice.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/password_field.dart';
import 'package:reservation_app/features/auth/presentation/signup_page.dart';
import 'package:reservation_app/features/auth/presentation/welcome_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/sequence_random.dart';

/// 出ている通知を閉じる（次の通知が出たかを見分けるため）。
Future<void> _hideSnackBar(WidgetTester tester) async {
  ScaffoldMessenger.of(
    tester.element(find.byType(SnackBar)),
  ).hideCurrentSnackBar();
  await tester.pumpAndSettle();
  expect(find.byType(SnackBar), findsNothing);
}

void main() {
  testWidgets(
    '上から順に、見出し・入力欄とログイン・「または」・Apple と Google・新規登録の入口・「デモ」・お試しのボタンを並べる',
    (tester) async {
      final app = await AppHarness.pump(tester);
      await app.openLogin();

      final order = [
        find.text('登録したメールアドレスとパスワードを入力してください。'),
        find.byKey(LoginPage.emailFieldKey),
        find.byKey(LoginPage.passwordFieldKey),
        find.byKey(LoginPage.loginButtonKey),
        find.text('または'),
        find.byKey(LoginPage.signInWithAppleKey),
        find.byKey(LoginPage.signInWithGoogleKey),
        find.byKey(LoginPage.signupEntryKey),
        find.text('デモ'),
        find.byKey(LoginPage.tryAsCustomerKey),
        find.byKey(LoginPage.tryAsStaffKey),
      ];
      final ys = [for (final finder in order) tester.getCenter(finder).dy];
      expect(ys, orderedEquals([...ys]..sort()));
      expect(
        find.descendant(
          of: find.byKey(LoginPage.loginButtonKey),
          matching: find.text('ログイン'),
        ),
        findsOneWidget,
      );
      expect(find.text('メールアドレス'), findsOneWidget);
      expect(find.text('パスワード'), findsOneWidget);
      expect(find.text('Appleでサインイン'), findsOneWidget);
      expect(find.text('Googleでログイン'), findsOneWidget);
      expect(find.text('アカウントをお持ちでない方は'), findsOneWidget);
      expect(find.text('新規登録'), findsOneWidget);
      expect(find.text('お客さんとして試す'), findsOneWidget);
      expect(find.text('スタッフとして試す'), findsOneWidget);
      // 左上に戻るを置く（#97）。「パスワードをお忘れの方」は置かない。
      expect(find.byKey(LoginPage.backKey), findsOneWidget);
      expect(
        tester.getCenter(find.byKey(LoginPage.backKey)).dy,
        lessThan(ys.first),
      );
      expect(find.text('パスワードをお忘れの方'), findsNothing);
    },
  );

  group('左上の戻る（#97）', () {
    testWidgets('ようこそから開いたときは、ようこそに戻る', (tester) async {
      final app = await AppHarness.pump(tester);
      await app.openLogin();
      expect(app.location, '/login');

      await app.tap(LoginPage.backKey);

      expect(app.location, '/welcome');
      expect(find.byType(WelcomePage), findsOneWidget);
    });

    testWidgets('URL で直接開いたときも、ようこそに移る', (tester) async {
      final app = await AppHarness.pump(tester);
      await app.open('/login');

      await app.tap(LoginPage.backKey);

      expect(app.location, '/welcome');
    });
  });

  testWidgets('目のボタンで、パスワードを見せたり隠したりできる', (tester) async {
    final app = await AppHarness.pump(tester);
    await app.openLogin();
    await app.enterText(LoginPage.passwordFieldKey, 'secret');

    bool obscured() => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byKey(LoginPage.passwordFieldKey),
            matching: find.byType(EditableText),
          ),
        )
        .obscureText;

    bool slashed() =>
        tester.widget<AppIcon>(find.byKey(PasswordFieldKeys.eyeIcon)).glyph ==
        AppIconGlyph.eyeOff;

    expect(obscured(), isTrue);
    expect(find.byTooltip('パスワードを表示'), findsOneWidget);
    // デザイン案と同じ目のアイコン（22px）。見せている間は斜めの線を足す。
    expect(
      tester.getSize(find.byKey(PasswordFieldKeys.eyeIcon)),
      const Size(22, 22),
    );
    expect(slashed(), isFalse);
    await app.tap(LoginPage.passwordVisibilityKey);
    expect(obscured(), isFalse);
    expect(find.byTooltip('パスワードを隠す'), findsOneWidget);
    expect(slashed(), isTrue);
    await app.tap(LoginPage.passwordVisibilityKey);
    expect(obscured(), isTrue);
  });

  group('準備中のボタン', () {
    for (final (name, key) in [
      ('Appleでサインイン', LoginPage.signInWithAppleKey),
      ('Googleでログイン', LoginPage.signInWithGoogleKey),
    ]) {
      testWidgets('「$name」を押すと「準備中です」を出し、ログインも保存もしない', (tester) async {
        final app = await AppHarness.pump(tester);
        await app.openLogin();

        await app.tap(key);

        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.text('準備中です'),
          ),
          findsOneWidget,
        );
        expect(app.auth.calls, isEmpty);
        expect(app.auth.currentUser, isNull);
        expect(app.location, '/login');
      });
    }
  });

  group('新規登録の入口', () {
    for (final useEmulator in [true, false]) {
      testWidgets(
        '${useEmulator ? 'エミュレータ' : '公開デモ'}のビルドでも、「新規登録」で /signup に進む',
        (tester) async {
          final app = await AppHarness.pump(tester, useEmulator: useEmulator);
          await app.openLogin();

          await app.tap(LoginPage.signupEntryKey);

          expect(app.location, '/signup');
          expect(find.byType(SignupPage), findsOneWidget);
        },
      );
    }
  });

  group('メールアドレスとパスワードのログイン', () {
    testWidgets('成功すると、お客さんは /home に進む', (tester) async {
      final auth = FakeAuthRepository()
        ..accounts['hanako@example.com'] = 'password'
        ..uidsByEmail['hanako@example.com'] = 'hanako';
      final app = await AppHarness.pump(tester, auth: auth);
      await app.openLogin();

      await app.enterText(LoginPage.emailFieldKey, 'hanako@example.com');
      await app.enterText(LoginPage.passwordFieldKey, 'password');
      await app.tap(LoginPage.loginButtonKey);

      expect(auth.calls, ['signIn:hanako@example.com']);
      expect(app.location, '/home');
    });

    testWidgets('失敗すると「メールアドレスまたはパスワードが違います」を入力欄の下に出す', (tester) async {
      final app = await AppHarness.pump(tester);
      await app.openLogin();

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
      await app.openLogin();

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
      await app.openLogin();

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
      await app.openLogin();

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

    testWidgets('同じ失敗が続いても、失敗するたびに画面下部に出す', (tester) async {
      final auth = FakeAuthRepository()
        ..nextError = const AuthNetworkException();
      final app = await AppHarness.pump(tester, auth: auth);
      await app.openLogin();
      await app.enterText(LoginPage.emailFieldKey, 'hanako@example.com');
      await app.enterText(LoginPage.passwordFieldKey, 'password');
      await app.tap(LoginPage.loginButtonKey);
      expect(find.byType(SnackBar), findsOneWidget);
      await _hideSnackBar(tester);

      auth.nextError = const AuthNetworkException();
      await app.tap(LoginPage.loginButtonKey);

      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('失敗の通知が出ている間にログインし直して進んでも、通知を持ち込まない（#53）', (
      tester,
    ) async {
      final auth = FakeAuthRepository()
        ..accounts['hanako@example.com'] = 'password'
        ..uidsByEmail['hanako@example.com'] = 'hanako'
        ..nextError = const AuthNetworkException();
      final app = await AppHarness.pump(tester, auth: auth);
      await app.openLogin();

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
      await app.openLogin();

      await app.enterText(LoginPage.emailFieldKey, 'hanako@example.com');
      await app.enterText(LoginPage.passwordFieldKey, 'wrong');
      await tester.tap(find.byKey(LoginPage.loginButtonKey));
      await tester.pump();
      await tester.tap(find.byKey(LoginPage.loginButtonKey));
      await tester.pump();

      for (final key in [
        LoginPage.loginButtonKey,
        LoginPage.signInWithAppleKey,
        LoginPage.signInWithGoogleKey,
        LoginPage.signupEntryKey,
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
      await app.openLogin();

      await app.tap(LoginPage.tryAsCustomerKey);

      expect(app.auth.calls, ['signInAnonymously:ゲスト-A1B2']);
      expect(app.auth.currentUser!.isAnonymous, isTrue);
      // プロフィールを作ったあとに、表示名をお名前（姓 名）に書き直す（#134 要件 6）。
      expect(app.auth.updatedDisplayNames, ['ゲスト　A1B2']);
      expect(app.auth.currentUser!.displayName, 'ゲスト　A1B2');
      expect(app.location, '/home');
    });

    testWidgets(
      '「スタッフとして試す」で、入力なしでデモ用スタッフアカウントにログインし、管理者のホーム（/staff/home）に進む',
      (
        tester,
      ) async {
        final app = await AppHarness.pump(tester);
        await app.openLogin();

        await app.tap(LoginPage.tryAsStaffKey);

        expect(app.auth.calls, ['signIn:demo-staff@example.com']);
        expect(app.location, '/staff/home');
      },
    );

    testWidgets('デモ用スタッフアカウントのパスワードが変えられていたら、画面下部に失敗を出す', (
      tester,
    ) async {
      final auth = FakeAuthRepository()
        ..accounts['demo-staff@example.com'] = 'changed';
      final app = await AppHarness.pump(tester, auth: auth);
      await app.openLogin();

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
      await app.openLogin();
      await app.tap(LoginPage.tryAsStaffKey);

      for (final path in [
        '/staff/home',
        '/staff/reservations',
        '/staff/schedule',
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
      await app.openLogin();

      await app.enterText(LoginPage.emailFieldKey, 'staff2@example.com');
      await app.enterText(LoginPage.passwordFieldKey, 'password');
      await app.tap(LoginPage.loginButtonKey);

      expect(app.location, '/staff/home');
      expect(find.text(notice), findsNothing);
    });

    testWidgets('ログアウトすると消える', (tester) async {
      final app = await AppHarness.pump(tester);
      await app.openLogin();
      await app.tap(LoginPage.tryAsStaffKey);

      await app.auth.signOut();
      await tester.pumpAndSettle();

      expect(find.text(notice), findsNothing);
    });

    testWidgets('帯が消えても、画面の木の形は変えない（Router を作り直さない）', (tester) async {
      final app = await AppHarness.pump(tester);
      await app.openLogin();
      await app.tap(LoginPage.tryAsStaffKey);
      final router = find.byWidgetPredicate((widget) => widget is Router);
      final before = tester.element(router);

      await app.auth.signOut();
      await tester.pumpAndSettle();

      expect(app.location, '/welcome');
      expect(tester.element(router), same(before));
    });
  });
}
