import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/widgets/app_labeled_text_field.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/signup_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/sequence_random.dart';

Future<AppHarness> _openSignup(
  WidgetTester tester, {
  FakeAuthRepository? auth,
  bool useEmulator = true,
  Random? random,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: auth,
    useEmulator: useEmulator,
    random: random,
  );
  await app.openLogin();
  await app.tap(LoginPage.signupEntryKey);
  return app;
}

Future<void> _fill(
  AppHarness app, {
  String name = '山田花子',
  String email = 'hanako@example.com',
  String password = 'password',
}) async {
  await app.enterText(SignupPage.nameFieldKey, name);
  await app.enterText(SignupPage.emailFieldKey, email);
  await app.enterText(SignupPage.passwordFieldKey, password);
}

bool _submitEnabled(WidgetTester tester) => tester
    .widget<FilledButton>(
      find.descendant(
        of: find.byKey(SignupPage.submitButtonKey),
        matching: find.byType(FilledButton),
      ),
    )
    .enabled;

String _valueOf(WidgetTester tester, Key key) => tester
    .widget<EditableText>(
      find.descendant(of: find.byKey(key), matching: find.byType(EditableText)),
    )
    .controller
    .text;

const _closedNotice = 'このデモでは新規登録を受け付けていません。下のボタンからお試しください';

void main() {
  testWidgets(
    '上部バーの見出しは「アカウント登録」で、説明・お名前（補足の文）・メールアドレス・パスワード・「登録する」を並べる',
    (tester) async {
      await _openSignup(tester);

      expect(
        find.descendant(
          of: find.byType(AppTopBar),
          matching: find.text('アカウント登録'),
        ),
        findsOneWidget,
      );
      final order = [
        find.text('ご予約に必要な情報を登録してください。'),
        find.byKey(SignupPage.nameFieldKey),
        find.text('お名前は、予約したときにスタッフの予約一覧に表示されます。'),
        find.byKey(SignupPage.emailFieldKey),
        find.byKey(SignupPage.passwordFieldKey),
        find.byKey(SignupPage.submitButtonKey),
      ];
      final ys = [for (final finder in order) tester.getCenter(finder).dy];
      expect(ys, orderedEquals([...ys]..sort()));
      expect(find.text('お名前'), findsOneWidget);
      expect(find.text('登録する'), findsOneWidget);
      // 3 つとも必須の印を付ける。
      expect(
        find.byKey(AppLabeledTextFieldKeys.requiredMark),
        findsNWidgets(3),
      );
      // 登録の追加の項目（アカウントの Spec で足す）は出さない。
      for (final label in ['姓', '名', 'セイ', 'メイ', '電話番号', '生年月日']) {
        expect(find.text(label), findsNothing);
      }
      expect(find.byType(Checkbox), findsNothing);
      // エミュレータのビルドでは、案内とお試しのボタンを出さない。
      expect(find.text(_closedNotice), findsNothing);
      expect(find.byKey(SignupPage.tryAsCustomerKey), findsNothing);
    },
  );

  testWidgets('目のボタンで、パスワードを見せたり隠したりできる', (tester) async {
    final app = await _openSignup(tester);
    await app.enterText(SignupPage.passwordFieldKey, 'secret');

    bool obscured() => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byKey(SignupPage.passwordFieldKey),
            matching: find.byType(EditableText),
          ),
        )
        .obscureText;

    expect(obscured(), isTrue);
    await app.tap(SignupPage.passwordVisibilityKey);
    expect(obscured(), isFalse);
  });

  testWidgets('3 つの入力欄が埋まるまで「登録する」を押せない', (tester) async {
    final app = await _openSignup(tester);

    expect(_submitEnabled(tester), isFalse);
    await _fill(app, name: '  ');
    expect(_submitEnabled(tester), isFalse);
    await app.enterText(SignupPage.nameFieldKey, '山田花子');
    expect(_submitEnabled(tester), isTrue);
  });

  testWidgets('登録すると、お名前を表示名に保存したアカウントでログインし、/home に進む', (tester) async {
    final app = await _openSignup(tester);

    await _fill(app);
    await app.tap(SignupPage.submitButtonKey);

    expect(app.auth.calls, ['signUp:山田花子:hanako@example.com']);
    expect(app.auth.currentUser!.displayName, '山田花子');
    expect(app.location, '/home');
  });

  testWidgets('使用済みのメールアドレスでは「このメールアドレスはすでに登録されています」を出す', (
    tester,
  ) async {
    final auth = FakeAuthRepository()..accounts['hanako@example.com'] = 'x';
    final app = await _openSignup(tester, auth: auth);

    await _fill(app);
    await app.tap(SignupPage.submitButtonKey);

    expect(app.location, '/signup');
    expect(find.text('このメールアドレスはすでに登録されています'), findsOneWidget);
    // 入力した内容は消さない。
    expect(_valueOf(tester, SignupPage.nameFieldKey), '山田花子');
  });

  testWidgets('その他の失敗は、画面下部に「保存できませんでした…」を出す', (tester) async {
    final auth = FakeAuthRepository()..nextError = const AuthNetworkException();
    final app = await _openSignup(tester, auth: auth);

    await _fill(app);
    await app.tap(SignupPage.submitButtonKey);

    expect(app.location, '/signup');
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('保存できませんでした。通信状況を確認して、もう一度お試しください'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('一時的にロックされたら、画面下部に「しばらく時間をおいて…」を出す', (tester) async {
    final auth = FakeAuthRepository()
      ..nextError = const TooManyRequestsException();
    final app = await _openSignup(tester, auth: auth);

    await _fill(app);
    await app.tap(SignupPage.submitButtonKey);

    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('しばらく時間をおいてから、もう一度お試しください'),
      ),
      findsOneWidget,
    );
    expect(find.text('このメールアドレスはすでに登録されています'), findsNothing);
  });

  testWidgets('ログイン画面の「新規登録」から開いたときは、上部バーの戻るでログイン画面に戻る', (tester) async {
    final app = await _openSignup(tester);

    await app.tap(AppTopBarKeys.back);

    expect(app.location, '/login');
  });

  testWidgets('ようこその「アカウントを作成」から開いたときは、上部バーの戻るでようこそに戻る', (
    tester,
  ) async {
    final app = await AppHarness.pump(tester, useEmulator: true);
    await app.openSignup();
    expect(app.location, '/signup');

    await app.tap(AppTopBarKeys.back);

    expect(app.location, '/welcome');
  });

  testWidgets('URL で直接開いたときは、上部バーの戻るでようこそに移る（デザイン案の戻る先）', (
    tester,
  ) async {
    final app = await AppHarness.pump(tester, useEmulator: true);
    await app.open('/signup');

    await app.tap(AppTopBarKeys.back);

    expect(app.location, '/welcome');
  });

  group('公開デモのビルド（エミュレータを使わない）', () {
    testWidgets('入力はできるが「登録する」は押せず、その下に案内と「お客さんとして試す」を出す', (
      tester,
    ) async {
      final app = await _openSignup(tester, useEmulator: false);

      await _fill(app);

      expect(_valueOf(tester, SignupPage.nameFieldKey), '山田花子');
      expect(_valueOf(tester, SignupPage.emailFieldKey), 'hanako@example.com');
      expect(_submitEnabled(tester), isFalse);
      final notice = find.byKey(SignupPage.closedNoticeKey);
      expect(
        find.descendant(
          of: notice,
          matching: find.text(_closedNotice),
          matchRoot: true,
        ),
        findsOneWidget,
        reason: '案内の文言は signupClosedNotice',
      );
      final order = [
        find.byKey(SignupPage.submitButtonKey),
        notice,
        find.byKey(SignupPage.tryAsCustomerKey),
      ];
      final ys = [for (final finder in order) tester.getCenter(finder).dy];
      expect(ys, orderedEquals([...ys]..sort()));

      await tester.tap(find.byKey(SignupPage.submitButtonKey));
      await tester.pumpAndSettle();
      expect(app.auth.calls, isEmpty);
    });

    testWidgets(
      '「お客さんとして試す」で、ログイン画面と同じ匿名のアカウントでログインし、/home に進む',
      (tester) async {
        final app = await _openSignup(
          tester,
          useEmulator: false,
          random: SequenceRandom([0, 27, 1, 28]),
        );

        await app.tap(SignupPage.tryAsCustomerKey);

        expect(app.auth.calls, ['signInAnonymously:ゲスト-A1B2']);
        expect(app.auth.currentUser!.isAnonymous, isTrue);
        expect(app.location, '/home');
      },
    );

    for (final pushed in [true, false]) {
      testWidgets(
        '「お客さんとして試す」の失敗は、画面下部に出し、押し直せる'
        '（${pushed ? 'ログイン画面から進んだとき' : 'URL で直接開いたとき'}）',
        (tester) async {
          final auth = FakeAuthRepository()
            ..nextError = const AuthNetworkException();
          final AppHarness app;
          if (pushed) {
            app = await _openSignup(tester, auth: auth, useEmulator: false);
          } else {
            app = await AppHarness.pump(tester, auth: auth);
            await app.open('/signup');
          }

          await app.tap(SignupPage.tryAsCustomerKey);

          expect(app.location, '/signup');
          expect(
            find.text('保存できませんでした。通信状況を確認して、もう一度お試しください'),
            findsOneWidget,
          );
          // 押し直せる。
          expect(
            tester
                .widget<OutlinedButton>(
                  find.descendant(
                    of: find.byKey(SignupPage.tryAsCustomerKey),
                    matching: find.byType(OutlinedButton),
                  ),
                )
                .enabled,
            isTrue,
          );
        },
      );
    }
  });
}
