import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_labeled_text_field.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/profile/domain/profile_draft.dart';
import 'package:reservation_app/features/profile/presentation/profile_edit_page.dart';
import 'package:reservation_app/features/reservation/presentation/my_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_profile_repository.dart';
import '../../../support/session_expired.dart';

const _uid = 'customer-1';

const _member = AuthUser(
  uid: _uid,
  isAnonymous: false,
  email: 'hanako@example.com',
  displayName: '山田　花子',
);

const _guest = AuthUser(uid: _uid, isAnonymous: true, displayName: 'ゲスト-A1B2');

const _fields = ProfileFields(
  lastName: '山田',
  firstName: '花子',
  lastNameKana: 'ヤマダ',
  firstNameKana: 'ハナコ',
  phoneNumber: '09012345678',
  birthDate: JstDate(1980, 4, 12),
  bodyNote: '腰痛あり',
);

const _profile = CustomerProfile(memberNumber: 12, fields: _fields);

/// 日本時間 2026-11-12（木）9:00。
final DateTime _now = DateTime.parse('2026-11-12T09:00:00+09:00');

Finder _field(ProfileDraftField field) =>
    find.byKey(ProfileEditKeys.field(field));

/// [finder] の入力欄の今の文字。
String _textOf(WidgetTester tester, Finder finder) =>
    tester.widget<TextFormField>(finder).controller!.text;

TextField _textField(WidgetTester tester, Finder finder) => tester.widget(
  find.descendant(of: finder, matching: find.byType(TextField)),
);

/// [field] の欄の下に出ている文（エラーの文）。
Finder _errorUnder(ProfileDraftField field, String text) =>
    find.descendant(of: _field(field), matching: find.text(text));

FilledButton _saveButton(WidgetTester tester) => tester.widget(
  find.descendant(
    of: find.byKey(ProfileEditKeys.save),
    matching: find.byType(FilledButton),
  ),
);

/// マイページを開いてから、プロフィール編集を開く。
Future<AppHarness> _openEditor(
  WidgetTester tester, {
  AuthUser user = _member,
  CustomerProfile profile = _profile,
  FakeProfileRepository? profiles,
  double textScale = 1,
  bool useEmulator = false,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: user),
    profiles: profiles ?? FakeProfileRepository(profiles: {_uid: profile}),
    now: _now,
    textScale: textScale,
    useEmulator: useEmulator,
  );
  await app.open(AppRoutes.mypage);
  await app.tap(MyPageKeys.profileEdit);
  expect(app.location, AppRoutes.mypageProfile);
  return app;
}

Future<void> _enter(
  AppHarness app,
  ProfileDraftField field,
  String text,
) async {
  await app.tester.ensureVisible(_field(field));
  await app.enterText(ProfileEditKeys.field(field), text);
}

void main() {
  group('開いたとき（#134 要件 36〜38）', () {
    testWidgets('今のプロフィールの値を入れて出す。メールアドレスはアカウントのもの', (tester) async {
      await _openEditor(tester);

      expect(find.text('プロフィール編集'), findsOneWidget);
      expect(_textOf(tester, _field(ProfileDraftField.lastName)), '山田');
      expect(_textOf(tester, _field(ProfileDraftField.firstName)), '花子');
      expect(_textOf(tester, _field(ProfileDraftField.lastNameKana)), 'ヤマダ');
      expect(_textOf(tester, _field(ProfileDraftField.firstNameKana)), 'ハナコ');
      expect(
        _textOf(tester, _field(ProfileDraftField.phoneNumber)),
        '09012345678',
      );
      expect(
        _textOf(tester, find.byKey(ProfileEditKeys.email)),
        'hanako@example.com',
      );
      expect(
        _textOf(tester, _field(ProfileDraftField.birthDate)),
        '1980/04/12',
      );
      expect(_textOf(tester, _field(ProfileDraftField.bodyNote)), '腰痛あり');
      // 下のタブは「マイページ」を選んだまま。
      final tab = tester.widget<Semantics>(
        find
            .ancestor(
              of: find.byKey(AppTabKeys.customerMypage),
              matching: find.byType(Semantics),
            )
            .first,
      );
      expect(tab.properties.selected, isTrue);
    });

    testWidgets('必須の欄（姓・名・セイ・メイ・電話番号）にだけ、必須の印を付ける（#240）', (
      tester,
    ) async {
      await _openEditor(tester);

      /// [finder] の入力欄の、ラベルの行の必須の印。
      Finder markOf(Finder finder) => find.descendant(
        of: find.ancestor(
          of: finder,
          matching: find.byType(AppLabeledTextField),
        ),
        matching: find.byKey(AppLabeledTextFieldKeys.requiredMark),
      );

      for (final field in [
        ProfileDraftField.lastName,
        ProfileDraftField.firstName,
        ProfileDraftField.lastNameKana,
        ProfileDraftField.firstNameKana,
        ProfileDraftField.phoneNumber,
      ]) {
        expect(markOf(_field(field)), findsOneWidget, reason: field.name);
      }
      for (final field in [
        ProfileDraftField.birthDate,
        ProfileDraftField.bodyNote,
      ]) {
        expect(markOf(_field(field)), findsNothing, reason: field.name);
      }
      expect(markOf(find.byKey(ProfileEditKeys.email)), findsNothing);
      expect(
        find.byKey(AppLabeledTextFieldKeys.requiredMark),
        findsNWidgets(5),
      );
      expect(find.text('必須'), findsNWidgets(5));
    });

    testWidgets('お試しのお客さんのメールアドレスの欄には「未登録」と出し、押しても直せない', (
      tester,
    ) async {
      await _openEditor(
        tester,
        user: _guest,
        profile: const CustomerProfile(
          memberNumber: 1,
          fields: ProfileFields(lastName: 'ゲスト', firstName: 'A1B2'),
        ),
      );

      final email = find.byKey(ProfileEditKeys.email);
      expect(_textOf(tester, email), '未登録');
      expect(_textField(tester, email).readOnly, isTrue);
      await tester.tap(email, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(
        _textField(tester, email).focusNode?.hasFocus ?? false,
        isFalse,
        reason: '押しても何も起きない',
      );
      expect(_textOf(tester, email), '未登録');
    });

    testWidgets('読み込み中は進行表示を出す', (tester) async {
      final profiles = FakeProfileRepository(profiles: {_uid: _profile})
        ..watchGate = Completer<void>();
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _member),
        profiles: profiles,
        now: _now,
        settle: false,
      );
      await tester.pump();
      app.router.go(AppRoutes.mypageProfile);
      await tester.pump();
      await tester.pump();

      expect(app.location, AppRoutes.mypageProfile);
      expect(
        find.descendant(
          of: find.byType(ProfileEditPage),
          matching: find.byKey(AsyncSectionKeys.loading),
        ),
        findsOneWidget,
      );
      expect(find.byKey(ProfileEditKeys.save), findsNothing);

      profiles.watchGate!.complete();
      await tester.pumpAndSettle();
      expect(_textOf(tester, _field(ProfileDraftField.lastName)), '山田');
    });

    testWidgets('開く前にドキュメントがなくなっていたら、入力欄の代わりにエラーと「再試行」を出す', (
      tester,
    ) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _member),
        profiles: FakeProfileRepository(profiles: {_uid: _profile}),
        now: _now,
      );
      app.profiles.deleteProfile(_uid);
      await app.open(AppRoutes.mypageProfile);

      expect(
        find.descendant(
          of: find.byType(ProfileEditPage),
          matching: find.byKey(AsyncSectionKeys.failed),
        ),
        findsOneWidget,
      );
      expect(find.byKey(ProfileEditKeys.save), findsNothing);
      expect(app.profiles.created, isEmpty, reason: '作り直さない');

      app.profiles.putProfile(_uid, _profile);
      await app.tap(AsyncSectionKeys.retry);
      expect(_textOf(tester, _field(ProfileDraftField.lastName)), '山田');
    });

    testWidgets('入れたあとにドキュメントがなくなったら、入力を残したまま、上にエラーと「再試行」を出す', (
      tester,
    ) async {
      final app = await _openEditor(tester);
      await _enter(app, ProfileDraftField.lastName, '佐藤');

      app.profiles.deleteProfile(_uid);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(AsyncSectionKeys.failed));
      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      expect(find.text('読み込めませんでした'), findsOneWidget);
      expect(_textOf(tester, _field(ProfileDraftField.lastName)), '佐藤');
      expect(app.profiles.created, isEmpty, reason: '作り直さない');

      // ドキュメントがまたできていれば、再試行で読める。入力は残る。
      app.profiles.putProfile(_uid, _profile);
      await app.tap(AsyncSectionKeys.retry);
      expect(find.byKey(AsyncSectionKeys.failed), findsNothing);
      expect(_textOf(tester, _field(ProfileDraftField.lastName)), '佐藤');
    });

    testWidgets('開いたあとにプロフィールが変わっても、入れた値は上書きしない', (tester) async {
      final app = await _openEditor(tester);

      app.profiles.changeProfile(_uid, _fields.copyWith(lastName: '佐藤'));
      await tester.pumpAndSettle();
      expect(_textOf(tester, _field(ProfileDraftField.lastName)), '山田');
    });
  });

  group('入力の決まり（#134 要件 19〜25）', () {
    testWidgets('必須の欄が埋まるまで「保存する」は押せない', (tester) async {
      final app = await _openEditor(
        tester,
        user: _guest,
        profile: const CustomerProfile(
          memberNumber: 1,
          fields: ProfileFields(lastName: 'ゲスト', firstName: 'A1B2'),
        ),
      );
      expect(_saveButton(tester).onPressed, isNull);

      await _enter(app, ProfileDraftField.lastNameKana, 'ゲスト');
      await _enter(app, ProfileDraftField.firstNameKana, 'エー');
      expect(_saveButton(tester).onPressed, isNull, reason: '電話番号がまだ空');

      await _enter(app, ProfileDraftField.phoneNumber, '09012345678');
      expect(_saveButton(tester).onPressed, isNotNull);

      await _enter(app, ProfileDraftField.firstName, '　');
      expect(_saveButton(tester).onPressed, isNull, reason: '空白だけは埋まっていない');
    });

    testWidgets('押したときに、合わない欄の下にエラーの文を出し、最初の欄にフォーカスを移し、書き込まない', (
      tester,
    ) async {
      final app = await _openEditor(tester);

      await _enter(app, ProfileDraftField.firstNameKana, 'Hanako');
      await _enter(app, ProfileDraftField.phoneNumber, '12345');
      // 最初の欄が見えないところまで動かしておく。
      await tester.ensureVisible(find.byKey(ProfileEditKeys.save));
      await tester.pumpAndSettle();
      await app.tap(ProfileEditKeys.save);

      expect(
        _errorUnder(ProfileDraftField.firstNameKana, '全角カタカナで入力してください'),
        findsOneWidget,
      );
      expect(
        _errorUnder(ProfileDraftField.phoneNumber, '電話番号を正しく入力してください'),
        findsOneWidget,
      );
      expect(
        _textField(
          tester,
          _field(ProfileDraftField.firstNameKana),
        ).focusNode!.hasFocus,
        isTrue,
      );
      // 最初の欄が画面の中に見えている。
      final top = tester.getTopLeft(_field(ProfileDraftField.firstNameKana)).dy;
      expect(top, greaterThanOrEqualTo(0));
      expect(top, lessThan(844));
      expect(app.profiles.updateCalls, isEmpty);
      expect(app.location, AppRoutes.mypageProfile);

      // 直した欄のエラーの文は消える。
      await _enter(app, ProfileDraftField.firstNameKana, 'ハナコ');
      expect(
        _errorUnder(ProfileDraftField.firstNameKana, '全角カタカナで入力してください'),
        findsNothing,
      );
    });

    testWidgets('姓・名が 21 文字のときは、その欄の下にエラーの文を出す', (tester) async {
      final app = await _openEditor(tester);

      await _enter(app, ProfileDraftField.lastName, 'あ' * 21);
      await app.tap(ProfileEditKeys.save);

      expect(
        _errorUnder(ProfileDraftField.lastName, '20文字以内で入力してください'),
        findsOneWidget,
      );
      expect(app.profiles.updateCalls, isEmpty);
    });

    // デスクトップと Web では、入力欄の外を押すとフォーカスが外れ、1 行の入力欄は
    // フォーカスを得ると文字をすべて選ぶ（選択が変わるので、入力欄が「変わった」と知らせる）。
    // 「保存する」を押すと、合わない欄にフォーカスが戻って、この知らせが来る（#242）。
    group('フォーカスを得ると文字をすべて選ぶ環境でも、エラーの文を出す（#242）', () {
      testWidgets('合わない欄にカーソルがあるまま「保存する」を押したとき', (tester) async {
        final app = await _openEditor(tester);

        await _enter(app, ProfileDraftField.lastName, 'あ' * 21);
        await app.tap(ProfileEditKeys.save);

        expect(
          _errorUnder(ProfileDraftField.lastName, '20文字以内で入力してください'),
          findsOneWidget,
        );
        final lastName = _textField(tester, _field(ProfileDraftField.lastName));
        expect(lastName.focusNode!.hasFocus, isTrue);
        expect(
          lastName.controller!.selection,
          const TextSelection(baseOffset: 0, extentOffset: 21),
          reason: 'フォーカスが戻って、文字をすべて選んでいる（エラーを消していた知らせ）',
        );
        expect(app.profiles.updateCalls, isEmpty);

        // 文字を直した欄のエラーの文は消える。
        await _enter(app, ProfileDraftField.lastName, '山田');
        expect(
          _errorUnder(ProfileDraftField.lastName, '20文字以内で入力してください'),
          findsNothing,
        );
      }, variant: TargetPlatformVariant.desktop());

      testWidgets('エラーが出ている欄を押しただけでは、エラーの文を残す', (tester) async {
        final app = await _openEditor(tester);
        await _enter(app, ProfileDraftField.lastName, 'あ' * 21);
        await app.tap(ProfileEditKeys.save);
        final controller = _textField(
          tester,
          _field(ProfileDraftField.lastName),
        ).controller!;
        expect(controller.selection.isCollapsed, isFalse);
        expect(
          _errorUnder(ProfileDraftField.lastName, '20文字以内で入力してください'),
          findsOneWidget,
          reason: '押す前は出ている（欄を押して消えたときだけ、最後で落ちる）',
        );

        await app.tap(ProfileEditKeys.field(ProfileDraftField.lastName));

        expect(
          controller.selection.isCollapsed,
          isTrue,
          reason: '押した所にカーソルが移っている（文字が同じままの知らせ）',
        );
        expect(
          _errorUnder(ProfileDraftField.lastName, '20文字以内で入力してください'),
          findsOneWidget,
        );
      }, variant: TargetPlatformVariant.desktop());

      // セイ・メイは、フォーカスが外れたときにカタカナに変えるので、姓とは知らせの順番が違う。
      testWidgets('合わないセイにカーソルがあるまま「保存する」を押したとき', (tester) async {
        final app = await _openEditor(tester);

        await _enter(app, ProfileDraftField.lastNameKana, 'やまだA');
        await app.tap(ProfileEditKeys.save);

        expect(_textOf(tester, _field(ProfileDraftField.lastNameKana)), 'ヤマダA');
        expect(
          _errorUnder(ProfileDraftField.lastNameKana, '全角カタカナで入力してください'),
          findsOneWidget,
        );
        expect(
          _textField(
            tester,
            _field(ProfileDraftField.lastNameKana),
          ).focusNode!.hasFocus,
          isTrue,
        );
        expect(app.profiles.updateCalls, isEmpty);
      }, variant: TargetPlatformVariant.desktop());

      testWidgets('別の欄にカーソルを移してから「保存する」を押したとき', (tester) async {
        final app = await _openEditor(tester);

        await _enter(app, ProfileDraftField.lastName, 'あ' * 21);
        await _enter(app, ProfileDraftField.phoneNumber, '09012345678');
        await app.tap(ProfileEditKeys.save);

        expect(
          _errorUnder(ProfileDraftField.lastName, '20文字以内で入力してください'),
          findsOneWidget,
        );
        expect(
          _textField(
            tester,
            _field(ProfileDraftField.lastName),
          ).focusNode!.hasFocus,
          isTrue,
        );
        expect(app.profiles.updateCalls, isEmpty);
      }, variant: TargetPlatformVariant.desktop());
    });

    testWidgets('セイ・メイが 21 文字のときは「全角カタカナで入力してください」を出す', (tester) async {
      final app = await _openEditor(tester);

      await _enter(app, ProfileDraftField.lastNameKana, 'ア' * 21);
      await app.tap(ProfileEditKeys.save);

      expect(
        _errorUnder(ProfileDraftField.lastNameKana, '全角カタカナで入力してください'),
        findsOneWidget,
      );
      expect(app.profiles.updateCalls, isEmpty);
    });

    testWidgets('お身体についてが 501 文字のときは「500文字以内で入力してください」を出す', (
      tester,
    ) async {
      final app = await _openEditor(tester);

      await _enter(app, ProfileDraftField.bodyNote, 'あ' * 501);
      await app.tap(ProfileEditKeys.save);

      expect(
        _errorUnder(ProfileDraftField.bodyNote, '500文字以内で入力してください'),
        findsOneWidget,
      );
      expect(app.profiles.updateCalls, isEmpty);
    });

    testWidgets('ひらがなのセイ・メイはカタカナに変わり、電話番号は数字だけで保存する', (tester) async {
      final app = await _openEditor(tester);

      // 打っている間は変えず、欄からフォーカスが外れたら変える。
      await _enter(app, ProfileDraftField.lastNameKana, 'さとう');
      expect(
        _textOf(tester, _field(ProfileDraftField.lastNameKana)),
        'さとう',
      );
      await _enter(app, ProfileDraftField.phoneNumber, '０８０－１１１１－２２２２');
      expect(
        _textOf(tester, _field(ProfileDraftField.lastNameKana)),
        'サトウ',
      );
      await app.tap(ProfileEditKeys.save);

      expect(
        app.profiles.updateCalls.single.fields,
        _fields.copyWith(lastNameKana: 'サトウ', phoneNumber: '08011112222'),
      );
    });

    testWidgets('生年月日は、カレンダーで 1900/01/01〜今日から選べ、「×」で空に戻せる', (
      tester,
    ) async {
      final app = await _openEditor(tester);

      await app.tap(ProfileEditKeys.field(ProfileDraftField.birthDate));
      final picker = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(picker.firstDate, DateTime(1900));
      expect(picker.lastDate, DateTime(2026, 11, 12));
      expect(picker.initialDate, DateTime(1980, 4, 12));

      await tester.tap(find.text('20'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(
        _textOf(tester, _field(ProfileDraftField.birthDate)),
        '1980/04/20',
      );

      await app.tap(ProfileEditKeys.birthDateClear);
      expect(_textOf(tester, _field(ProfileDraftField.birthDate)), '');
      expect(find.byKey(ProfileEditKeys.birthDateClear), findsNothing);

      await app.tap(ProfileEditKeys.save);
      expect(app.profiles.updateCalls.single.fields.birthDate, isNull);
    });

    testWidgets('カレンダーの今日は、日本時間の今日', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _member),
        profiles: FakeProfileRepository(profiles: {_uid: _profile}),
        // 日本時間 2026-11-13 0:00（UTC ではまだ 11/12）。
        now: DateTime.utc(2026, 11, 12, 15),
      );
      await app.open(AppRoutes.mypageProfile);

      await app.tap(ProfileEditKeys.field(ProfileDraftField.birthDate));
      final picker = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(picker.lastDate, DateTime(2026, 11, 13));
      expect(picker.currentDate, DateTime(2026, 11, 13));
    });
  });

  group('保存（#134 要件 6・39〜41）', () {
    testWidgets('保存すると、マイページに戻って「保存しました」と出し、お名前がすぐ変わる', (tester) async {
      final app = await _openEditor(tester);

      await _enter(app, ProfileDraftField.lastName, ' 佐藤 ');
      await app.tap(ProfileEditKeys.save);

      expect(app.location, AppRoutes.mypage);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
      expect(find.text('保存しました'), findsOneWidget);
      expect(
        app.profiles.updateCalls.single,
        (uid: _uid, fields: _fields.copyWith(lastName: '佐藤')),
      );
      expect(
        tester.widget<Text>(find.byKey(MyPageKeys.name)).data,
        '佐藤　花子 様',
      );
      // 表示名にもお名前を書く。
      expect(app.auth.updatedDisplayNames, ['佐藤　花子']);

      // ホームのあいさつも新しいお名前になる。
      await app.tap(AppTabKeys.customerHome);
      expect(
        tester.widget<Text>(find.byKey(HomeKeys.customerName)).data,
        contains('佐藤　花子'),
      );
    });

    testWidgets('変更がないときは、書き込まずにマイページに戻る', (tester) async {
      final app = await _openEditor(tester);

      await app.tap(ProfileEditKeys.save);

      expect(app.location, AppRoutes.mypage);
      expect(app.profiles.updateCalls, isEmpty);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsNothing);
    });

    testWidgets('保存中は、ボタンに進行表示を出し、入力と戻るを止める', (tester) async {
      final profiles = FakeProfileRepository(profiles: {_uid: _profile})
        ..updateGate = Completer<void>();
      final app = await _openEditor(tester, profiles: profiles);

      await _enter(app, ProfileDraftField.lastName, '佐藤');
      await tester.ensureVisible(find.byKey(ProfileEditKeys.save));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ProfileEditKeys.save));
      await tester.pump();

      expect(find.byKey(ProfileEditKeys.saving), findsOneWidget);
      expect(
        _textField(tester, _field(ProfileDraftField.lastName)).enabled,
        isFalse,
      );
      expect(
        _textField(tester, _field(ProfileDraftField.bodyNote)).enabled,
        isFalse,
      );

      // 上部のバーの戻る・端末の戻る・下のタブでは離れず、ダイアログも出さない。
      await tester.tap(find.byKey(AppTopBarKeys.back));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.tap(find.byKey(AppTabKeys.customerHome));
      await tester.pump();
      expect(app.location, AppRoutes.mypageProfile);
      expect(find.byType(DiscardChangesDialog), findsNothing);

      profiles.updateGate!.complete();
      await tester.pumpAndSettle();
      expect(app.location, AppRoutes.mypage);
      expect(profiles.updateCalls, hasLength(1));
    });

    testWidgets('保存に失敗したら、通知を出し、入力を残したまま画面にとどまる', (tester) async {
      final profiles = FakeProfileRepository(profiles: {_uid: _profile})
        ..nextUpdateError = const WriteNetworkException();
      final app = await _openEditor(tester, profiles: profiles);

      await _enter(app, ProfileDraftField.lastName, '佐藤');
      await app.tap(ProfileEditKeys.save);

      expect(app.location, AppRoutes.mypageProfile);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(find.text('保存できませんでした。通信状況を確認して、もう一度お試しください'), findsOneWidget);
      expect(_textOf(tester, _field(ProfileDraftField.lastName)), '佐藤');
      expect(app.auth.updatedDisplayNames, isEmpty);

      // もう一度押せば保存できる。
      await app.tap(ProfileEditKeys.save);
      expect(app.location, AppRoutes.mypage);
    });

    testWidgets('認証の失効なら、D-11 を出し、閉じるとログアウトしてログイン画面に移る', (tester) async {
      final profiles = FakeProfileRepository(profiles: {_uid: _profile})
        ..nextUpdateError = const WriteSessionExpiredException();
      final app = await _openEditor(tester, profiles: profiles);

      await _enter(app, ProfileDraftField.lastName, '佐藤');
      await app.tap(ProfileEditKeys.save);

      await acceptSessionExpired(app);
      expect(app.auth.calls, contains('signOut'));
      expect(app.location, AppRoutes.login);
    });

    testWidgets('「保存する」を押したときも、ひらがなのセイ・メイを欄の中でカタカナに変える', (
      tester,
    ) async {
      final app = await _openEditor(tester);

      await _enter(app, ProfileDraftField.firstNameKana, 'はなえ');
      await app.tap(ProfileEditKeys.save);

      expect(
        app.profiles.updateCalls.single.fields.firstNameKana,
        'ハナエ',
      );
    });

    testWidgets('開いたあとにドキュメントがなくなっていたら、保存は通信の失敗として知らせ、ログアウトしない', (
      tester,
    ) async {
      final app = await _openEditor(tester);
      await _enter(app, ProfileDraftField.lastName, '佐藤');
      app.profiles.deleteProfile(_uid);
      await tester.pumpAndSettle();

      await app.tap(ProfileEditKeys.save);

      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(find.byType(SessionExpiredDialog), findsNothing);
      expect(app.auth.calls, isNot(contains('signOut')));
      expect(app.location, AppRoutes.mypageProfile);
      expect(_textOf(tester, _field(ProfileDraftField.lastName)), '佐藤');
    });

    testWidgets('お試しのお客さんも、同じ入力の決まりで保存できる', (tester) async {
      final app = await _openEditor(
        tester,
        user: _guest,
        profile: const CustomerProfile(
          memberNumber: 1,
          fields: ProfileFields(lastName: 'ゲスト', firstName: 'A1B2'),
        ),
      );

      await _enter(app, ProfileDraftField.lastName, '山田');
      await _enter(app, ProfileDraftField.firstName, '花子');
      await _enter(app, ProfileDraftField.lastNameKana, 'やまだ');
      await _enter(app, ProfileDraftField.firstNameKana, 'はなこ');
      await _enter(app, ProfileDraftField.phoneNumber, '090-1234-5678');
      await app.tap(ProfileEditKeys.save);

      expect(app.location, AppRoutes.mypage);
      expect(
        app.profiles.updateCalls.single.fields,
        const ProfileFields(
          lastName: '山田',
          firstName: '花子',
          lastNameKana: 'ヤマダ',
          firstNameKana: 'ハナコ',
          phoneNumber: '09012345678',
        ),
      );
    });
  });

  group('戻るとき（#134 要件 42）', () {
    testWidgets('変えていなければ、上部のバーの戻るで、D-09 を出さずにマイページに戻る', (tester) async {
      final app = await _openEditor(tester);

      await app.tap(AppTopBarKeys.back);

      expect(find.byType(DiscardChangesDialog), findsNothing);
      expect(app.location, AppRoutes.mypage);
    });

    testWidgets('変えていなければ、端末の戻るで、D-09 を出さずにマイページに戻る', (tester) async {
      final app = await _openEditor(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(DiscardChangesDialog), findsNothing);
      expect(app.location, AppRoutes.mypage);
    });

    testWidgets('変えていなければ、下のタブで、D-09 を出さずに移る', (tester) async {
      final app = await _openEditor(tester);

      await app.tap(AppTabKeys.customerHome);

      expect(find.byType(DiscardChangesDialog), findsNothing);
      expect(app.location, AppRoutes.home);
    });

    testWidgets('変えたあと、上部のバーの戻るで D-09 を出す。「編集を続ける」でとどまり、「保存せずに戻る」で戻る', (
      tester,
    ) async {
      final app = await _openEditor(tester);
      await _enter(app, ProfileDraftField.bodyNote, '肩こり');

      await app.tap(AppTopBarKeys.back);
      expect(find.byType(DiscardChangesDialog), findsOneWidget);
      expect(find.text('変更を保存せずに戻りますか？'), findsOneWidget);
      expect(find.text('入力した内容は失われます。'), findsOneWidget);
      expect(find.text('保存せずに戻る'), findsOneWidget);
      expect(find.text('編集を続ける'), findsOneWidget);

      await app.tap(DiscardChangesDialog.keepEditingKey);
      expect(find.byType(DiscardChangesDialog), findsNothing);
      expect(app.location, AppRoutes.mypageProfile);
      expect(_textOf(tester, _field(ProfileDraftField.bodyNote)), '肩こり');

      await app.tap(AppTopBarKeys.back);
      await app.tap(DiscardChangesDialog.discardKey);
      expect(app.location, AppRoutes.mypage);
      expect(app.profiles.updateCalls, isEmpty);
    });

    testWidgets('変えたあと、端末の戻るで D-09 を出す', (tester) async {
      final app = await _openEditor(tester);
      await _enter(app, ProfileDraftField.lastName, '佐藤');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(DiscardChangesDialog), findsOneWidget);

      // ダイアログで端末の戻るを押すと、ダイアログだけを閉じてとどまる。
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(DiscardChangesDialog), findsNothing);
      expect(app.location, AppRoutes.mypageProfile);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await app.tap(DiscardChangesDialog.discardKey);
      expect(app.location, AppRoutes.mypage);
    });

    testWidgets('変えたあと、下のタブで D-09 を出す。「編集を続ける」ではタブも切り替わらない', (
      tester,
    ) async {
      final app = await _openEditor(tester);
      await _enter(app, ProfileDraftField.lastName, '佐藤');

      await app.tap(AppTabKeys.customerHome);
      expect(find.byType(DiscardChangesDialog), findsOneWidget);
      await app.tap(DiscardChangesDialog.keepEditingKey);
      expect(app.location, AppRoutes.mypageProfile);
      expect(find.byType(HomePage), findsNothing);

      await app.tap(AppTabKeys.customerHome);
      await app.tap(DiscardChangesDialog.discardKey);
      expect(app.location, AppRoutes.home);
    });

    testWidgets('変えたあと、今選ばれている「マイページ」のタブでも D-09 を出す', (tester) async {
      final app = await _openEditor(tester);
      await _enter(app, ProfileDraftField.lastName, '佐藤');

      await app.tap(AppTabKeys.customerMypage);
      expect(find.byType(DiscardChangesDialog), findsOneWidget);
      await app.tap(DiscardChangesDialog.keepEditingKey);
      expect(app.location, AppRoutes.mypageProfile);

      await app.tap(AppTabKeys.customerMypage);
      await app.tap(DiscardChangesDialog.discardKey);
      expect(app.location, AppRoutes.mypage);
      // 戻ったマイページのお名前は、保存していないので変わらない。
      expect(
        tester.widget<Text>(find.byKey(MyPageKeys.name)).data,
        '山田　花子 様',
      );
    });

    testWidgets('保存する値が同じ入力（電話番号にハイフンを足しただけ・前後の空白）では、D-09 を出さない', (
      tester,
    ) async {
      final app = await _openEditor(tester);
      await _enter(app, ProfileDraftField.phoneNumber, '090-1234-5678');
      await _enter(app, ProfileDraftField.lastName, '山田 ');

      await app.tap(AppTopBarKeys.back);
      expect(find.byType(DiscardChangesDialog), findsNothing);
      expect(app.location, AppRoutes.mypage);
    });

    testWidgets('入力を元に戻したときは、変えていないものとして D-09 を出さない', (tester) async {
      final app = await _openEditor(tester);
      await _enter(app, ProfileDraftField.lastName, '佐藤');
      await _enter(app, ProfileDraftField.lastName, '山田');

      await app.tap(AppTopBarKeys.back);
      expect(find.byType(DiscardChangesDialog), findsNothing);
      expect(app.location, AppRoutes.mypage);
    });
  });

  testWidgets('文字の大きさ 2.0 でも、はみ出さず、最後の欄とボタンまで動かせる', (tester) async {
    final app = await _openEditor(tester, textScale: 2);

    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.byKey(ProfileEditKeys.save),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ProfileEditPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final save = tester.getRect(find.byKey(ProfileEditKeys.save));
    final tabBarTop = tester.getTopLeft(find.byKey(AppTabKeys.customerHome)).dy;
    expect(save.bottom, lessThanOrEqualTo(tabBarTop));
    expect(
      tester.getRect(_field(ProfileDraftField.bodyNote)).top,
      lessThan(save.top),
    );

    // ボタンまで届いて、押せる。
    await _enter(app, ProfileDraftField.bodyNote, '肩こり');
    await tester.scrollUntilVisible(
      find.byKey(ProfileEditKeys.save),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ProfileEditPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await app.tap(ProfileEditKeys.save);
    expect(app.location, AppRoutes.mypage);
  });

  group('公開デモのビルドの注意書き', () {
    const notice =
        'このデモでは、本物のお名前・電話番号・生年月日・お身体のことは入力しないでください。'
        '入力した内容は、ほかの方から見られることがあります（毎日、夜中から朝のあいだに消えます）';

    testWidgets('公開デモのビルドでは、入力欄の上に、本物の情報を入れないよう注意書きを出す', (
      tester,
    ) async {
      await _openEditor(tester);

      final shown = find.byKey(ProfileEditKeys.demoNotice);
      expect(
        find.descendant(
          of: shown,
          matching: find.text(notice),
          matchRoot: true,
        ),
        findsOneWidget,
      );
      expect(
        tester.getBottomLeft(shown).dy,
        lessThan(tester.getTopLeft(_field(ProfileDraftField.lastName)).dy),
      );
    });

    testWidgets('読み込みに失敗したときは、エラーと「再試行」の下・入力欄の上に出す', (
      tester,
    ) async {
      final app = await _openEditor(tester);
      app.profiles.deleteProfile(_uid);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(AsyncSectionKeys.failed));
      await tester.pumpAndSettle();

      final failed = tester.getRect(find.byKey(AsyncSectionKeys.failed));
      final shown = tester.getRect(find.byKey(ProfileEditKeys.demoNotice));
      final lastName = tester.getRect(_field(ProfileDraftField.lastName));
      expect(failed.bottom, lessThanOrEqualTo(shown.top));
      expect(shown.bottom, lessThanOrEqualTo(lastName.top));
    });

    testWidgets('エミュレータに接続したビルドでは、注意書きを出さない', (tester) async {
      await _openEditor(tester, useEmulator: true);

      expect(find.byKey(ProfileEditKeys.demoNotice), findsNothing);
      expect(find.text(notice), findsNothing);
    });
  });

  group('閉じている途中に、もう一度開いたとき（#221）', () {
    /// 保存せずにマイページに戻り、閉じるアニメーションが終わる前に、プロフィール編集を
    /// もう一度開く。
    Future<void> reopenWhileClosing(WidgetTester tester, AppHarness app) async {
      app.router.go(AppRoutes.mypage);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      app.router.go(AppRoutes.mypageProfile);
      await tester.pumpAndSettle();
    }

    testWidgets('前の画面の入力を引き継がず、保存済みの値で開き、そのまま保存しても書き込まない', (
      tester,
    ) async {
      final app = await _openEditor(tester);
      await _enter(app, ProfileDraftField.lastName, '佐藤');

      await reopenWhileClosing(tester, app);

      expect(app.location, AppRoutes.mypageProfile);
      expect(_textOf(tester, _field(ProfileDraftField.lastName)), '山田');
      await app.tap(ProfileEditKeys.save);

      expect(app.profiles.updateCalls, isEmpty);
      expect(app.location, AppRoutes.mypage);
    });

    testWidgets('開き直した画面で入れた値を保存する', (tester) async {
      final app = await _openEditor(tester);
      await _enter(app, ProfileDraftField.lastName, '佐藤');

      await reopenWhileClosing(tester, app);
      await _enter(app, ProfileDraftField.firstName, '桜');
      await app.tap(ProfileEditKeys.save);

      expect(
        app.profiles.updateCalls.single,
        (uid: _uid, fields: _fields.copyWith(firstName: '桜')),
      );
    });
  });
}
