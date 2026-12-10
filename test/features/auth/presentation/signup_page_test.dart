import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_labeled_text_field.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';
import 'package:reservation_app/features/auth/presentation/signup_page.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/profile/domain/profile_draft.dart';
import 'package:reservation_app/features/reservation/presentation/my_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_profile_repository.dart';
import '../../../support/sequence_random.dart';

Future<AppHarness> _openSignup(
  WidgetTester tester, {
  FakeAuthRepository? auth,
  FakeProfileRepository? profiles,
  bool useEmulator = true,
  Random? random,
  double textScale = 1,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: auth,
    profiles: profiles,
    useEmulator: useEmulator,
    random: random,
    textScale: textScale,
  );
  await app.openLogin();
  await app.tap(LoginPage.signupEntryKey);
  return app;
}

Key _field(ProfileDraftField field) => SignupPage.field(field);

Future<void> _enter(AppHarness app, ProfileDraftField field, String text) =>
    app.enterText(_field(field), text);

Future<void> _fill(
  AppHarness app, {
  String lastName = '山田',
  String firstName = '花子',
  String lastNameKana = 'ヤマダ',
  String firstNameKana = 'ハナコ',
  String phoneNumber = '090-1234-5678',
  String email = 'hanako@example.com',
  String password = 'password',
}) async {
  await _enter(app, ProfileDraftField.lastName, lastName);
  await _enter(app, ProfileDraftField.firstName, firstName);
  await _enter(app, ProfileDraftField.lastNameKana, lastNameKana);
  await _enter(app, ProfileDraftField.firstNameKana, firstNameKana);
  await _enter(app, ProfileDraftField.phoneNumber, phoneNumber);
  await app.enterText(SignupPage.emailFieldKey, email);
  await app.enterText(SignupPage.passwordFieldKey, password);
}

/// [_fill] の既定の入力で作るプロフィールの項目。
const _filledFields = ProfileFields(
  lastName: '山田',
  firstName: '花子',
  lastNameKana: 'ヤマダ',
  firstNameKana: 'ハナコ',
  phoneNumber: '09012345678',
);

bool _submitEnabled(WidgetTester tester) => tester
    .widget<FilledButton>(
      find.descendant(
        of: find.byKey(SignupPage.submitButtonKey),
        matching: find.byType(FilledButton),
      ),
    )
    .enabled;

EditableText _editable(WidgetTester tester, Key key) =>
    tester.widget<EditableText>(
      find.descendant(of: find.byKey(key), matching: find.byType(EditableText)),
    );

String _valueOf(WidgetTester tester, Key key) =>
    _editable(tester, key).controller.text;

/// [key] の入力欄の下に出ている文（エラーの文など）。
Finder _textUnder(Key key, String text) =>
    find.descendant(of: find.byKey(key), matching: find.text(text));

String _homeName(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(HomeKeys.customerName)).data!;

String _myPageName(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(MyPageKeys.name)).data!;

const _closedNotice = 'このデモでは新規登録を受け付けていません。下のボタンからお試しください';

void main() {
  testWidgets(
    '上部バーの見出しは「アカウント登録」で、説明・姓・名・セイ・メイ・電話番号・メールアドレス・パスワード・生年月日・「登録する」を並べる',
    (tester) async {
      await _openSignup(tester);

      expect(
        find.descendant(
          of: find.byType(AppTopBar),
          matching: find.text('アカウント登録'),
        ),
        findsOneWidget,
      );
      final lead = find.text(
        'ご予約に必要な情報を登録してください。\n登録した情報は予約確認のご連絡にのみ使用します。',
      );
      expect(lead, findsOneWidget);
      // 上から順に並ぶ（姓と名、セイとメイは同じ行で、左から順に並ぶ）。
      final rows = [
        lead,
        find.byKey(_field(ProfileDraftField.lastName)),
        find.byKey(_field(ProfileDraftField.lastNameKana)),
        find.byKey(_field(ProfileDraftField.phoneNumber)),
        find.byKey(SignupPage.emailFieldKey),
        find.byKey(SignupPage.passwordFieldKey),
        find.byKey(_field(ProfileDraftField.birthDate)),
        find.byKey(SignupPage.submitButtonKey),
      ];
      final ys = [for (final finder in rows) tester.getCenter(finder).dy];
      expect(ys, orderedEquals([...ys]..sort()));
      for (final (left, right) in [
        (ProfileDraftField.lastName, ProfileDraftField.firstName),
        (ProfileDraftField.lastNameKana, ProfileDraftField.firstNameKana),
      ]) {
        final l = tester.getCenter(find.byKey(_field(left)));
        final r = tester.getCenter(find.byKey(_field(right)));
        expect(l.dy, r.dy);
        expect(l.dx, lessThan(r.dx));
      }
      for (final label in [
        '姓',
        '名',
        'セイ',
        'メイ',
        '電話番号',
        'メールアドレス',
        'パスワード',
        '生年月日',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('登録する'), findsOneWidget);
      // 生年月日のほかの 7 つに必須の印を付ける。
      expect(
        find.byKey(AppLabeledTextFieldKeys.requiredMark),
        findsNWidgets(7),
      );
      // 「お名前」の欄と、前の補足の文はない。お身体についても出さない。
      expect(find.text('お名前'), findsNothing);
      expect(find.text('お名前は、予約したときにスタッフの予約一覧に表示されます。'), findsNothing);
      expect(find.textContaining('お身体'), findsNothing);
      // 規約への同意は出さない。
      expect(find.byType(Checkbox), findsNothing);
      expect(find.textContaining('利用規約'), findsNothing);
      expect(find.textContaining('プライバシーポリシー'), findsNothing);
      // エミュレータのビルドでは、案内とお試しのボタンを出さない。
      expect(find.text(_closedNotice), findsNothing);
      expect(find.byKey(SignupPage.tryAsCustomerKey), findsNothing);
    },
  );

  testWidgets('欄の中の案内（placeholder）と補足の文は、デザイン案のとおり（生年月日の補足は「任意」だけ）', (
    tester,
  ) async {
    await _openSignup(tester);

    String? hintOf(Key key) => tester
        .widget<TextField>(
          find.descendant(
            of: find.byKey(key),
            matching: find.byType(TextField),
          ),
        )
        .decoration
        ?.hintText;

    expect(
      {
        for (final key in [
          _field(ProfileDraftField.lastName),
          _field(ProfileDraftField.firstName),
          _field(ProfileDraftField.lastNameKana),
          _field(ProfileDraftField.firstNameKana),
          _field(ProfileDraftField.phoneNumber),
          SignupPage.emailFieldKey,
          SignupPage.passwordFieldKey,
          _field(ProfileDraftField.birthDate),
        ])
          key: hintOf(key),
      }.values,
      [
        '山田',
        '花子',
        'ヤマダ',
        'ハナコ',
        '090-1234-5678',
        'example@mail.com',
        '8文字以上の英数字',
        '1980/01/01',
      ],
    );
    expect(find.text('当日の急な連絡にのみ使用します'), findsOneWidget);
    expect(find.text('任意'), findsOneWidget);
    expect(find.textContaining('お誕生月'), findsNothing);
    // 補足の文は、その欄の下に出す。
    expect(
      tester.getTopLeft(find.text('当日の急な連絡にのみ使用します')).dy,
      greaterThan(
        tester
            .getBottomLeft(find.byKey(_field(ProfileDraftField.phoneNumber)))
            .dy,
      ),
    );
    expect(
      tester.getTopLeft(find.text('任意')).dy,
      greaterThan(
        tester
            .getBottomLeft(find.byKey(_field(ProfileDraftField.birthDate)))
            .dy,
      ),
    );
    // 電話番号は、電話番号用のキーボード。
    expect(
      _editable(tester, _field(ProfileDraftField.phoneNumber)).keyboardType,
      TextInputType.phone,
    );
  });

  testWidgets('目のボタンで、パスワードを見せたり隠したりできる', (tester) async {
    final app = await _openSignup(tester);
    await app.enterText(SignupPage.passwordFieldKey, 'secret');

    bool obscured() =>
        _editable(tester, SignupPage.passwordFieldKey).obscureText;

    expect(obscured(), isTrue);
    await app.tap(SignupPage.passwordVisibilityKey);
    expect(obscured(), isFalse);
  });

  group('「登録する」を押せる条件（#134 要件 19）', () {
    testWidgets('生年月日のほかの必須の欄がすべて埋まると押せる', (tester) async {
      final app = await _openSignup(tester);
      expect(_submitEnabled(tester), isFalse);

      await _fill(app);
      expect(_submitEnabled(tester), isTrue);
    });

    for (final (label, clear) in <(String, Future<void> Function(AppHarness))>[
      ('姓', (app) => _enter(app, ProfileDraftField.lastName, '  ')),
      ('名', (app) => _enter(app, ProfileDraftField.firstName, '')),
      ('セイ', (app) => _enter(app, ProfileDraftField.lastNameKana, '')),
      ('メイ', (app) => _enter(app, ProfileDraftField.firstNameKana, ' ')),
      ('電話番号', (app) => _enter(app, ProfileDraftField.phoneNumber, '')),
      ('メールアドレス', (app) => app.enterText(SignupPage.emailFieldKey, ' ')),
      ('パスワード', (app) => app.enterText(SignupPage.passwordFieldKey, '')),
    ]) {
      testWidgets('$labelが空（空白だけ）のときは押せない', (tester) async {
        final app = await _openSignup(tester);
        await _fill(app);

        await clear(app);

        expect(_submitEnabled(tester), isFalse);
      });
    }
  });

  group('押したときの確かめ（#134 要件 20〜24）', () {
    testWidgets('合わない欄の下にエラーの文を出し、最初の欄にフォーカスを移して、登録しない', (tester) async {
      final app = await _openSignup(tester);
      await _fill(app, lastNameKana: 'yamada', phoneNumber: '1234');

      await app.tap(SignupPage.submitButtonKey);

      expect(
        _textUnder(_field(ProfileDraftField.lastNameKana), '全角カタカナで入力してください'),
        findsOneWidget,
      );
      expect(
        _textUnder(_field(ProfileDraftField.phoneNumber), '電話番号を正しく入力してください'),
        findsOneWidget,
      );
      expect(
        _editable(
          tester,
          _field(ProfileDraftField.lastNameKana),
        ).focusNode.hasFocus,
        isTrue,
      );
      expect(app.auth.calls, isEmpty);
      expect(app.location, AppRoutes.signup);

      // 直した欄のエラーは消える。
      await _enter(app, ProfileDraftField.lastNameKana, 'ヤマダ');
      expect(find.text('全角カタカナで入力してください'), findsNothing);
      expect(find.text('電話番号を正しく入力してください'), findsOneWidget);
    });

    // デスクトップと Web では、入力欄の外を押すとフォーカスが外れ、1 行の入力欄は
    // フォーカスを得ると文字をすべて選ぶ（選択が変わるので、入力欄が「変わった」と知らせる）。
    // 「登録する」を押すと、合わない欄にフォーカスが戻って、この知らせが来る（#242）。
    group('フォーカスを得ると文字をすべて選ぶ環境でも、エラーの文を出す（#242）', () {
      testWidgets('合わない欄にカーソルがあるまま「登録する」を押したとき', (tester) async {
        final app = await _openSignup(tester);
        await _fill(app);
        await _enter(app, ProfileDraftField.lastName, 'あ' * 21);

        await app.tap(SignupPage.submitButtonKey);

        expect(
          _textUnder(_field(ProfileDraftField.lastName), '20文字以内で入力してください'),
          findsOneWidget,
        );
        final lastName = _editable(tester, _field(ProfileDraftField.lastName));
        expect(lastName.focusNode.hasFocus, isTrue);
        expect(
          lastName.controller.selection,
          const TextSelection(baseOffset: 0, extentOffset: 21),
          reason: 'フォーカスが戻って、文字をすべて選んでいる（エラーを消していた知らせ）',
        );
        expect(app.auth.calls, isEmpty);

        // 文字を直した欄のエラーは消える。
        await _enter(app, ProfileDraftField.lastName, '山田');
        expect(find.text('20文字以内で入力してください'), findsNothing);
      }, variant: TargetPlatformVariant.desktop());

      testWidgets('エラーが出ている欄を押しただけでは、エラーの文を残す', (tester) async {
        final app = await _openSignup(tester);
        await _fill(app);
        await _enter(app, ProfileDraftField.lastName, 'あ' * 21);
        await app.tap(SignupPage.submitButtonKey);
        final controller = _editable(
          tester,
          _field(ProfileDraftField.lastName),
        ).controller;
        expect(controller.selection.isCollapsed, isFalse);
        expect(
          _textUnder(_field(ProfileDraftField.lastName), '20文字以内で入力してください'),
          findsOneWidget,
          reason: '押す前は出ている（欄を押して消えたときだけ、最後で落ちる）',
        );

        await app.tap(_field(ProfileDraftField.lastName));

        expect(
          controller.selection.isCollapsed,
          isTrue,
          reason: '押した所にカーソルが移っている（文字が同じままの知らせ）',
        );
        expect(
          _textUnder(_field(ProfileDraftField.lastName), '20文字以内で入力してください'),
          findsOneWidget,
        );
      }, variant: TargetPlatformVariant.desktop());

      // セイ・メイは、フォーカスが外れたときにカタカナに変えるので、姓とは知らせの順番が違う。
      testWidgets('合わないセイにカーソルがあるまま「登録する」を押したとき', (tester) async {
        final app = await _openSignup(tester);
        await _fill(app);
        await _enter(app, ProfileDraftField.lastNameKana, 'やまだA');

        await app.tap(SignupPage.submitButtonKey);

        expect(
          _valueOf(tester, _field(ProfileDraftField.lastNameKana)),
          'ヤマダA',
        );
        expect(
          _textUnder(
            _field(ProfileDraftField.lastNameKana),
            '全角カタカナで入力してください',
          ),
          findsOneWidget,
        );
        expect(
          _editable(
            tester,
            _field(ProfileDraftField.lastNameKana),
          ).focusNode.hasFocus,
          isTrue,
        );
        expect(app.auth.calls, isEmpty);
      }, variant: TargetPlatformVariant.desktop());

      testWidgets('別の欄にカーソルを移してから「登録する」を押したとき', (tester) async {
        final app = await _openSignup(tester);
        // 最後に入れるパスワードの欄に、カーソルがある。
        await _fill(app, lastName: 'あ' * 21);

        await app.tap(SignupPage.submitButtonKey);

        expect(
          _textUnder(_field(ProfileDraftField.lastName), '20文字以内で入力してください'),
          findsOneWidget,
        );
        expect(
          _editable(
            tester,
            _field(ProfileDraftField.lastName),
          ).focusNode.hasFocus,
          isTrue,
        );
        expect(app.auth.calls, isEmpty);
      }, variant: TargetPlatformVariant.desktop());
    });

    testWidgets('姓が 21 文字なら「20文字以内で入力してください」を出し、画面の上の欄まで動かす', (
      tester,
    ) async {
      final app = await _openSignup(tester);
      await _fill(app, lastName: 'あ' * 21);

      await app.tap(SignupPage.submitButtonKey);

      expect(
        _textUnder(_field(ProfileDraftField.lastName), '20文字以内で入力してください'),
        findsOneWidget,
      );
      final lastName = find.byKey(_field(ProfileDraftField.lastName));
      expect(
        _editable(
          tester,
          _field(ProfileDraftField.lastName),
        ).focusNode.hasFocus,
        isTrue,
      );
      expect(tester.getRect(lastName).top, greaterThanOrEqualTo(0));
      expect(app.auth.calls, isEmpty);
    });

    testWidgets('セイ・メイのひらがなはカタカナに変えて登録する', (tester) async {
      final app = await _openSignup(tester);
      await _fill(app, lastNameKana: 'やまだ', firstNameKana: 'はなこ');

      await app.tap(SignupPage.submitButtonKey);

      expect(app.auth.calls, ['signUp:hanako@example.com']);
      expect(app.profiles.createCalls.single.fields, _filledFields);
    });

    testWidgets('生年月日は、カレンダーで 1900/01/01〜今日から選び、「×」で空に戻せる', (tester) async {
      final app = await _openSignup(tester);

      await app.tap(_field(ProfileDraftField.birthDate));
      final picker = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(picker.firstDate, DateTime(1900));
      final today = JstDate.fromInstant(app.clock.now());
      expect(picker.lastDate, DateTime(today.year, today.month, today.day));
      // まだ選んでいないので、年から選ぶ。
      await tester.tap(find.textContaining('${today.year}').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('1'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      final expected =
          '${today.year}/${today.month.toString().padLeft(2, '0')}/01';
      expect(_valueOf(tester, _field(ProfileDraftField.birthDate)), expected);

      await app.tap(SignupPage.birthDateClearKey);
      expect(_valueOf(tester, _field(ProfileDraftField.birthDate)), '');
      expect(find.byKey(SignupPage.birthDateClearKey), findsNothing);
    });
  });

  group('登録の入力でプロフィールを作る（#134 要件 27）', () {
    testWidgets(
      '登録すると、入力した項目（電話番号は数字だけ）と生年月日でプロフィールと会員番号ができ、ホームとマイページのお名前が「姓 名」になる',
      (tester) async {
        final app = await _openSignup(tester);
        await _fill(app);
        await app.tap(_field(ProfileDraftField.birthDate));
        final today = JstDate.fromInstant(app.clock.now());
        await tester.tap(find.textContaining('${today.year}').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('1'));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        await app.tap(SignupPage.submitButtonKey);

        expect(app.auth.calls, ['signUp:hanako@example.com']);
        final uid = app.auth.currentUser!.uid;
        expect(
          app.profiles.profileOf(uid),
          CustomerProfile(
            memberNumber: 1,
            fields: _filledFields.copyWith(
              birthDate: JstDate(today.year, today.month, 1),
            ),
          ),
        );
        // 表示名には、作り終わったあとに「姓 名」を書く（#134 要件 6）。
        expect(app.auth.updatedDisplayNames, ['山田　花子']);
        expect(app.location, AppRoutes.home);
        expect(_homeName(tester), '山田　花子 さん');
        await app.open(AppRoutes.mypage);
        expect(_myPageName(tester), '山田　花子 様');
      },
    );

    testWidgets(
      'ログイン状態が先に流れても、作ったアカウントの uid と登録の入力を渡し終わるまではプロフィールを作らず、渡したら登録の入力で作る',
      (tester) async {
        final auth = FakeAuthRepository()
          ..accountCreatedGate = Completer<void>();
        final app = await _openSignup(tester, auth: auth);
        await _fill(app);

        await tester.ensureVisible(find.byKey(SignupPage.submitButtonKey));
        await tester.tap(find.byKey(SignupPage.submitButtonKey));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        // ログイン状態は流れているが、入力はまだ渡していない。
        expect(auth.currentUser, isNotNull);
        expect(app.profiles.createCalls, isEmpty);

        auth.accountCreatedGate!.complete();
        await tester.pumpAndSettle();

        expect(app.profiles.createCalls.single.fields, _filledFields);
        expect(app.location, AppRoutes.home);
      },
    );

    testWidgets('作れずにセッションの失敗の画面になっても、再試行で入力した値で作る（#134 要件 29）', (
      tester,
    ) async {
      final profiles = FakeProfileRepository()
        ..nextCreateError = const AuthNetworkException();
      final app = await _openSignup(tester, profiles: profiles);
      await _fill(app);

      await app.tap(SignupPage.submitButtonKey);
      expect(find.byKey(SessionGateKeys.retry), findsOneWidget);

      await app.tap(SessionGateKeys.retry);

      expect(profiles.createCalls, hasLength(2));
      expect(
        profiles.profileOf(app.auth.currentUser!.uid)?.fields,
        _filledFields,
      );
      expect(app.location, AppRoutes.home);
      expect(_homeName(tester), '山田　花子 さん');
    });
  });

  group('登録の入力の取り違え（#134 要件 27）', () {
    testWidgets(
      '登録が失敗したあと、同じアプリのまま、プロフィールのない別のアカウントでログインしても、その入力ではなく「入力が手元にないとき」の作り方で作る',
      (tester) async {
        final auth = FakeAuthRepository()
          ..accounts['hanako@example.com'] = 'x'
          ..accounts['taro@example.com'] = 'password'
          ..uidsByEmail['taro@example.com'] = 'taro';
        final app = await _openSignup(tester, auth: auth);
        await _fill(app);
        await app.tap(SignupPage.submitButtonKey);
        expect(find.text('このメールアドレスはすでに登録されています'), findsOneWidget);

        await app.tap(AppTopBarKeys.back);
        await app.enterText(LoginPage.emailFieldKey, 'taro@example.com');
        await app.enterText(LoginPage.passwordFieldKey, 'password');
        await app.tap(LoginPage.loginButtonKey);

        expect(app.location, AppRoutes.home);
        expect(
          app.profiles.profileOf('taro')?.fields,
          const ProfileFields(lastName: 'ゲスト'),
        );
      },
    );

    testWidgets(
      '作れずにログアウトしたあと、プロフィールのない別のアカウントでログインすると、その入力ではなく「入力が手元にないとき」の作り方で作る',
      (
        tester,
      ) async {
        final auth = FakeAuthRepository()
          ..accounts['taro@example.com'] = 'password'
          ..uidsByEmail['taro@example.com'] = 'taro';
        final profiles = FakeProfileRepository()
          ..nextCreateError = const AuthNetworkException();
        final app = await _openSignup(tester, auth: auth, profiles: profiles);
        await _fill(app);
        await app.tap(SignupPage.submitButtonKey);
        expect(find.byKey(SessionGateKeys.logout), findsOneWidget);

        await app.tap(SessionGateKeys.logout);
        await app.tap(LogoutDialog.confirmKey);
        await auth.signInWithEmailAndPassword(
          email: 'taro@example.com',
          password: 'password',
        );
        await tester.pumpAndSettle();

        expect(app.location, AppRoutes.home);
        expect(
          profiles.profileOf('taro')?.fields,
          const ProfileFields(lastName: 'ゲスト'),
        );
      },
    );

    testWidgets('作れずにログアウトしたあと、同じアカウントでログインし直しても、その入力では作らない', (
      tester,
    ) async {
      final profiles = FakeProfileRepository()
        ..nextCreateError = const AuthNetworkException();
      final app = await _openSignup(tester, profiles: profiles);
      await _fill(app);
      await app.tap(SignupPage.submitButtonKey);
      final uid = app.auth.currentUser!.uid;
      expect(find.byKey(SessionGateKeys.logout), findsOneWidget);

      await app.tap(SessionGateKeys.logout);
      await app.tap(LogoutDialog.confirmKey);
      expect(app.auth.currentUser, isNull);
      await app.auth.signInWithEmailAndPassword(
        email: 'hanako@example.com',
        password: 'password',
      );
      await tester.pumpAndSettle();

      expect(app.auth.currentUser!.uid, uid);
      expect(app.location, AppRoutes.home);
      expect(
        profiles.profileOf(uid)?.fields,
        const ProfileFields(lastName: 'ゲスト'),
      );
    });
  });

  testWidgets('使用済みのメールアドレスでは「このメールアドレスはすでに登録されています」を出す', (
    tester,
  ) async {
    final auth = FakeAuthRepository()..accounts['hanako@example.com'] = 'x';
    final app = await _openSignup(tester, auth: auth);

    await _fill(app);
    await app.tap(SignupPage.submitButtonKey);

    expect(app.location, AppRoutes.signup);
    expect(
      _textUnder(SignupPage.emailFieldKey, 'このメールアドレスはすでに登録されています'),
      findsOneWidget,
    );
    // 入力した内容は消さない。
    expect(_valueOf(tester, _field(ProfileDraftField.lastName)), '山田');
    expect(app.profiles.createCalls, isEmpty);
  });

  testWidgets('その他の失敗は、画面下部に「保存できませんでした…」を出す', (tester) async {
    final auth = FakeAuthRepository()..nextError = const AuthNetworkException();
    final app = await _openSignup(tester, auth: auth);

    await _fill(app);
    await app.tap(SignupPage.submitButtonKey);

    expect(app.location, AppRoutes.signup);
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('保存できませんでした。通信状況を確認して、もう一度お試しください'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('登録の失敗の通知は、失敗するたびに 1 回だけ出し、入力しても出し直さない', (
    tester,
  ) async {
    final auth = FakeAuthRepository()..nextError = const AuthNetworkException();
    final app = await _openSignup(tester, auth: auth);
    await _fill(app);
    await app.tap(SignupPage.submitButtonKey);
    expect(find.byType(SnackBar), findsOneWidget);
    ScaffoldMessenger.of(
      tester.element(find.byType(SnackBar)),
    ).hideCurrentSnackBar();
    await tester.pumpAndSettle();

    // 失敗のあとに入力しても、同じ失敗の通知を出し直さない。
    await _enter(app, ProfileDraftField.firstName, '花');
    await _enter(app, ProfileDraftField.firstName, '花子');
    expect(find.byType(SnackBar), findsNothing);

    // もう一度（同じ失敗で）失敗すると、また出す。
    auth.nextError = const AuthNetworkException();
    await app.tap(SignupPage.submitButtonKey);
    expect(find.byType(SnackBar), findsOneWidget);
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

  group('閉じている途中に、もう一度開いたとき（#271）', () {
    /// 登録せずにログイン画面に戻り、閉じるアニメーションが終わる前に、アカウント登録を
    /// もう一度開く。
    Future<void> reopenWhileClosing(WidgetTester tester, AppHarness app) async {
      app.router.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      unawaited(app.router.push(AppRoutes.signup));
      await tester.pumpAndSettle();
    }

    testWidgets('前の画面の入力を引き継がず、空の欄で開き、「登録する」は押せない', (tester) async {
      final app = await _openSignup(tester);
      await _fill(app);

      await reopenWhileClosing(tester, app);

      expect(app.location, AppRoutes.signup);
      expect(_valueOf(tester, _field(ProfileDraftField.lastName)), isEmpty);
      expect(_submitEnabled(tester), isFalse);
      // メールアドレスとパスワードだけでは、前の画面のプロフィールの入力で登録できない。
      await app.enterText(SignupPage.emailFieldKey, 'taro@example.com');
      await app.enterText(SignupPage.passwordFieldKey, 'password');
      expect(_submitEnabled(tester), isFalse);
    });

    testWidgets('前の画面の欄のエラーを出さない', (tester) async {
      final app = await _openSignup(tester);
      await _fill(app, lastNameKana: 'yamada');
      await app.tap(SignupPage.submitButtonKey);
      expect(find.text('全角カタカナで入力してください'), findsOneWidget);

      await reopenWhileClosing(tester, app);

      expect(find.text('全角カタカナで入力してください'), findsNothing);
    });

    testWidgets('開き直した画面で入れた値で登録する', (tester) async {
      final app = await _openSignup(tester);
      await _fill(app, firstName: '太郎');

      await reopenWhileClosing(tester, app);
      await _fill(app);
      await app.tap(SignupPage.submitButtonKey);

      expect(app.profiles.createCalls.single.fields, _filledFields);
    });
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

  testWidgets('文字の大きさ 2.0 でも、はみ出さず、最後の欄とボタンまで動かせる', (tester) async {
    final app = await _openSignup(tester, textScale: 2);
    final scrollable = find
        .descendant(
          of: find.byType(SignupPage),
          matching: find.byType(Scrollable),
        )
        .first;

    expect(tester.takeException(), isNull);
    await _fill(app);
    await tester.scrollUntilVisible(
      find.byKey(SignupPage.submitButtonKey),
      200,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final submit = tester.getRect(find.byKey(SignupPage.submitButtonKey));
    expect(submit.bottom, lessThanOrEqualTo(844));
    expect(
      tester.getRect(find.byKey(_field(ProfileDraftField.birthDate))).bottom,
      lessThan(submit.top),
    );

    // ボタンまで届いて、押せる。
    await app.tap(SignupPage.submitButtonKey);
    expect(app.location, AppRoutes.home);
  });

  group('公開デモのビルド（エミュレータを使わない）', () {
    testWidgets('新しい項目も入力はできるが「登録する」は押せず、その下に案内と「お客さんとして試す」を出す', (
      tester,
    ) async {
      final app = await _openSignup(tester, useEmulator: false);

      await _fill(app);

      expect(_valueOf(tester, _field(ProfileDraftField.lastName)), '山田');
      expect(_valueOf(tester, _field(ProfileDraftField.firstNameKana)), 'ハナコ');
      expect(
        _valueOf(tester, _field(ProfileDraftField.phoneNumber)),
        '090-1234-5678',
      );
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
        find.byKey(_field(ProfileDraftField.birthDate)),
        find.byKey(SignupPage.submitButtonKey),
        notice,
        find.byKey(SignupPage.tryAsCustomerKey),
      ];
      final ys = [for (final finder in order) tester.getCenter(finder).dy];
      expect(ys, orderedEquals([...ys]..sort()));

      await tester.ensureVisible(find.byKey(SignupPage.submitButtonKey));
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
