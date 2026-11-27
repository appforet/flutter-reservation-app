import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/welcome_sizes.dart';
import 'package:reservation_app/core/widgets/app_logo.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/signup_page.dart';
import 'package:reservation_app/features/auth/presentation/welcome_page.dart';
import 'package:reservation_app/features/home/presentation/shop_page.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_placeholder.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';

void main() {
  testWidgets(
    '上から順に、写真の場所・ロゴ・見出し・説明・「アカウントを作成」「ログイン」「登録せずにお店の情報を見る」を並べる',
    (tester) async {
      await AppHarness.pump(tester);

      final order = [
        find.text('メインビジュアル（院内・施術風景の写真）'),
        find.byType(AppLogo),
        find.text('ななかまど整体へ\nようこそ'),
        find.text('空き状況の確認からご予約まで、\nスマートフォンでいつでもかんたんに。'),
        find.byKey(WelcomeKeys.signup),
        find.byKey(WelcomeKeys.login),
        find.byKey(WelcomeKeys.shop),
      ];
      for (final finder in order) {
        expect(finder, findsOneWidget);
      }
      final ys = [for (final finder in order) tester.getCenter(finder).dy];
      expect(ys, orderedEquals([...ys]..sort()));
      expect(
        find.descendant(
          of: find.byKey(WelcomeKeys.signup),
          matching: find.text('アカウントを作成'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(WelcomeKeys.login),
          matching: find.text('ログイン'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(WelcomeKeys.shop),
          matching: find.text('登録せずにお店の情報を見る'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('写真の場所はデザイン案の高さで、ロゴの枠は写真の場所の左下に重なる', (tester) async {
    await AppHarness.pump(tester);

    final hero = tester.getRect(find.byType(MenuImagePlaceholder));
    expect(hero.top, 0);
    expect(hero.height, WelcomeSizes.heroHeight);
    expect(hero.width, 390);
    final logoBox = tester.getRect(
      find
          .ancestor(of: find.byType(AppLogo), matching: find.byType(Container))
          .first,
    );
    expect(logoBox.left, WelcomeSizes.logoBoxLeft);
    expect(logoBox.bottom, hero.bottom + WelcomeSizes.logoBoxOverhang);
    expect(logoBox.size, const Size.square(WelcomeSizes.logoBoxSize));
  });

  for (final bottomInset in [0.0, 34.0]) {
    testWidgets(
      '390×844 では、スクロールせずに、ボタンを画面の下から 40 に寄せる（ホームインジケータの高さ $bottomInset）',
      (tester) async {
        tester.view.padding = FakeViewPadding(bottom: bottomInset);
        addTearDown(tester.view.resetPadding);
        await AppHarness.pump(tester);

        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byType(WelcomePage),
            matching: find.byType(Scrollable),
          ),
        );
        expect(scrollable.position.maxScrollExtent, 0);
        final shopLink = tester.getRect(find.byKey(WelcomeKeys.shop));
        expect(shopLink.bottom, 844 - WelcomeSizes.bodyPadding.bottom);
      },
    );
  }

  testWidgets('ホームインジケータが下の余白より高いときは、その上にボタンを置く', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: 60);
    addTearDown(tester.view.resetPadding);
    await AppHarness.pump(tester);

    await tester.drag(find.byType(WelcomePage), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(tester.getRect(find.byKey(WelcomeKeys.shop)).bottom, 844 - 60);
  });

  for (final useEmulator in [true, false]) {
    testWidgets(
      '「アカウントを作成」で新規登録の画面（/signup）に進む'
      '（${useEmulator ? 'エミュレータのビルド' : '公開デモのビルド'}）',
      (tester) async {
        final app = await AppHarness.pump(tester, useEmulator: useEmulator);

        await app.tap(WelcomeKeys.signup);

        expect(app.location, '/signup');
        expect(find.byType(SignupPage), findsOneWidget);
      },
    );
  }

  testWidgets('「ログイン」でログイン画面（/login）に進む', (tester) async {
    final app = await AppHarness.pump(tester);

    await app.tap(WelcomeKeys.login);

    expect(app.location, '/login');
    expect(find.byType(LoginPage), findsOneWidget);
  });

  testWidgets('「登録せずにお店の情報を見る」で、ログインしていない人のお店（/welcome/shop）に進む', (
    tester,
  ) async {
    final app = await AppHarness.pump(tester);

    await app.tap(WelcomeKeys.shop);

    expect(app.location, '/welcome/shop');
    expect(find.byType(WelcomeShopPage), findsOneWidget);
  });

  for (final (name, open, tryAsCustomer) in [
    ('新規登録', WelcomeKeys.signup, SignupPage.tryAsCustomerKey),
    ('ログイン', WelcomeKeys.login, LoginPage.tryAsCustomerKey),
  ]) {
    testWidgets('$nameの画面で「お客さんとして試す」の処理中に戻ると、失敗はようこそが出す（#119 のレビュー）', (
      tester,
    ) async {
      final auth = FakeAuthRepository()
        ..gate = Completer<void>()
        ..nextError = const AuthNetworkException();
      final app = await AppHarness.pump(tester, auth: auth);
      await app.tap(open);
      // 新規登録の画面では、お試しのボタンは下のほうにある。
      await tester.ensureVisible(find.byKey(tryAsCustomer));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(tryAsCustomer));
      await tester.pump();

      final handled = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(handled, isTrue);
      expect(app.location, '/welcome');
      auth.gate!.complete();
      await tester.pumpAndSettle();

      expect(
        find.text('保存できませんでした。通信状況を確認して、もう一度お試しください'),
        findsOneWidget,
      );
    });
  }

  testWidgets('ボタンを続けて 2 回押しても、画面を 1 つだけ開く', (tester) async {
    final app = await AppHarness.pump(tester);

    await tester.tap(find.byKey(WelcomeKeys.login));
    await tester.tap(find.byKey(WelcomeKeys.login), warnIfMissed: false);
    await tester.pumpAndSettle();
    await app.tap(LoginPage.backKey);

    expect(app.location, '/welcome');
    expect(find.byType(LoginPage), findsNothing);
  });

  for (final (name, size, textScale) in [
    ('背の低い画面（390×600）', const Size(390, 600), 1.0),
    ('文字の大きさ 2.0', const Size(390, 844), 2.0),
  ]) {
    testWidgets('$nameでも、はみ出さず、いちばん下のリンクまでスクロールして押せる', (tester) async {
      final app = await AppHarness.pump(
        tester,
        size: size,
        textScale: textScale,
      );

      expect(tester.takeException(), isNull);
      await app.tap(WelcomeKeys.shop);

      expect(app.location, '/welcome/shop');
    });
  }
}
