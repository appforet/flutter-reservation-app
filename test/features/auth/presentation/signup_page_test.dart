import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/signup_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';

Future<AppHarness> _openSignup(
  WidgetTester tester, {
  FakeAuthRepository? auth,
}) async {
  final app = await AppHarness.pump(tester, auth: auth, useEmulator: true);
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

bool _submitEnabled(WidgetTester tester) =>
    tester
        .widget<FilledButton>(find.byKey(SignupPage.submitButtonKey))
        .onPressed !=
    null;

void main() {
  testWidgets('上部バーの見出しは「新規登録」で、お名前・メールアドレス・パスワード・説明・「登録する」を並べる', (
    tester,
  ) async {
    await _openSignup(tester);

    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('新規登録')),
      findsOneWidget,
    );
    final order = [
      find.byKey(SignupPage.nameFieldKey),
      find.byKey(SignupPage.emailFieldKey),
      find.byKey(SignupPage.passwordFieldKey),
      find.text('お名前は、予約したときにスタッフの予約一覧に表示されます。'),
      find.byKey(SignupPage.submitButtonKey),
    ];
    final ys = [for (final finder in order) tester.getCenter(finder).dy];
    expect(ys, orderedEquals([...ys]..sort()));
    expect(find.text('お名前'), findsOneWidget);
    expect(find.text('登録する'), findsOneWidget);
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
    expect(find.text('山田花子'), findsOneWidget);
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

  testWidgets('上部バーの戻るで、ログイン画面に戻る', (tester) async {
    final app = await _openSignup(tester);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(app.location, '/login');
  });

  testWidgets('URL で直接開いたときも、上部バーの戻るでログイン画面に移る', (tester) async {
    final app = await AppHarness.pump(tester, useEmulator: true);
    await app.open('/signup');

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(app.location, '/login');
  });
}
