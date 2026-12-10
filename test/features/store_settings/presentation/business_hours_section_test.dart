import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_section.dart';
import 'package:reservation_app/features/store_settings/presentation/unsaved_changes_dialog.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/session_expired.dart';

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

const int _monday = DateTime.monday;
const int _tuesday = DateTime.tuesday;

/// スタッフでログインして、営業時間・予約枠の画面を開く。
Future<AppHarness> _openHours(
  WidgetTester tester, {
  FakeStoreSettingsRepository? storeSettings,
  bool settle = true,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _staff),
    storeSettings: storeSettings,
  );
  app.router.go(AppRoutes.staffSchedule);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
  return app;
}

bool _saveEnabled(WidgetTester tester) =>
    tester
        .widget<ButtonStyleButton>(find.byKey(BusinessHoursKeys.save))
        .onPressed !=
    null;

bool _switchEnabled(WidgetTester tester, int weekday) =>
    tester
        .widget<Switch>(find.byKey(BusinessHoursKeys.openSwitch(weekday)))
        .onChanged !=
    null;

/// [selectKey] の時刻の選択を開き、[time] を選ぶ。
Future<void> _selectTime(
  WidgetTester tester,
  Key selectKey,
  JstTime time,
) async {
  await tester.tap(find.byKey(selectKey));
  await tester.pumpAndSettle();
  final option = find.byKey(BusinessHoursKeys.timeOption(time));
  // 一覧は見えている行の近くだけを作るので、選ぶ時刻の向きにスクロールする。
  final firstBuilt = tester
      .widgetList<DropdownMenuItem<JstTime>>(
        find.byType(DropdownMenuItem<JstTime>),
      )
      .first
      .value!;
  await tester.scrollUntilVisible(
    option,
    time.compareTo(firstBuilt) < 0 ? -48 : 48,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.pumpAndSettle();
  await tester.tap(option);
  await tester.pumpAndSettle();
}

Finder _textIn(Key key, String text) => find.descendant(
  of: find.byKey(key),
  matching: find.text(text),
  matchRoot: true,
);

void main() {
  group('表示', () {
    testWidgets('欄の見出し「曜日ごとの営業時間」と、月〜日の行・「保存する」が出る', (tester) async {
      await _openHours(tester);

      expect(find.text('曜日ごとの営業時間'), findsOneWidget);
      for (final day in ['月', '火', '水', '木', '金', '土', '日']) {
        expect(find.text(day), findsOneWidget, reason: day);
      }
      expect(_textIn(BusinessHoursKeys.save, '保存する'), findsOneWidget);
    });

    testWidgets('定休日の行は、スイッチがオフで「定休日」と出る。営業する行は開始〜終了の時刻が出る', (
      tester,
    ) async {
      await _openHours(tester);

      expect(
        tester
            .widget<Switch>(find.byKey(BusinessHoursKeys.openSwitch(_monday)))
            .value,
        isFalse,
      );
      expect(
        _textIn(BusinessHoursKeys.regularHoliday(_monday), '定休日'),
        findsOneWidget,
      );
      expect(find.byKey(BusinessHoursKeys.openTime(_monday)), findsNothing);

      expect(
        tester
            .widget<Switch>(find.byKey(BusinessHoursKeys.openSwitch(_tuesday)))
            .value,
        isTrue,
      );
      expect(_textIn(BusinessHoursKeys.openTime(_tuesday), '10:00'), findsOne);
      expect(_textIn(BusinessHoursKeys.closeTime(_tuesday), '19:00'), findsOne);
      expect(find.text('〜'), findsNWidgets(6));
    });

    testWidgets('行は、曜日・営業時間の枠・スイッチの順に並び、時刻は 1 つの枠に収まる', (tester) async {
      await _openHours(tester);

      final range = tester.getRect(
        find.byKey(BusinessHoursKeys.hoursRange(_tuesday)),
      );
      final open = tester.getRect(
        find.byKey(BusinessHoursKeys.openTime(_tuesday)),
      );
      final close = tester.getRect(
        find.byKey(BusinessHoursKeys.closeTime(_tuesday)),
      );
      final toggle = tester.getRect(
        find.byKey(BusinessHoursKeys.openSwitch(_tuesday)),
      );
      expect(range.contains(open.center), isTrue);
      expect(range.contains(close.center), isTrue);
      expect(range.height, greaterThanOrEqualTo(44));
      // 押せる範囲は、それぞれの時刻で 44×44 以上（枠の高さいっぱい）。
      for (final rect in [open, close]) {
        expect(rect.height, greaterThanOrEqualTo(44));
        expect(rect.width, greaterThanOrEqualTo(44));
      }
      expect(toggle.left, greaterThan(range.right));
      expect(
        tester.getRect(find.text('火')).right,
        lessThanOrEqualTo(range.left),
      );
    });

    testWidgets('終了時刻が開始時刻と同じか前の行は、営業時間の枠を差し色にする', (tester) async {
      await _openHours(tester);

      Color borderOf(int weekday) {
        final box = tester.widget<Container>(
          find.byKey(BusinessHoursKeys.hoursRange(weekday)),
        );
        return ((box.decoration! as BoxDecoration).border! as Border).top.color;
      }

      expect(borderOf(_tuesday), AppColors.line);
      await _selectTime(
        tester,
        BusinessHoursKeys.closeTime(_tuesday),
        const JstTime(10, 0),
      );
      expect(borderOf(_tuesday), AppColors.accent);
    });

    testWidgets('スイッチには「○曜日を営業日にする」、時刻には「開始時刻」「終了時刻」の読み上げが付く', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _openHours(tester);

      expect(find.bySemanticsLabel('月曜日を営業日にする'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^開始時刻')), findsNWidgets(6));
      expect(find.bySemanticsLabel(RegExp('^終了時刻')), findsNWidgets(6));
      semantics.dispose();
    });

    testWidgets('読み込み中は進行表示を出し、「保存する」は出して押せなくする（#281 要件 3）', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.businessHours.hold = true;
      await _openHours(tester, storeSettings: storeSettings, settle: false);

      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
      expect(find.byKey(BusinessHoursKeys.save), findsOneWidget);
      expect(_saveEnabled(tester), isFalse);
    });

    testWidgets('読み込みに失敗したら「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.businessHours.error = StateError('読めない');
      final app = await _openHours(tester, storeSettings: storeSettings);

      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      expect(find.text('読み込めませんでした'), findsOneWidget);
      expect(find.byKey(BusinessHoursKeys.save), findsOneWidget);
      expect(_saveEnabled(tester), isFalse);

      storeSettings.businessHours.error = null;
      await app.tap(AsyncSectionKeys.retry);

      expect(find.byKey(BusinessHoursKeys.openSwitch(_tuesday)), findsOne);
      // 変更がないので、まだ押せない。
      expect(_saveEnabled(tester), isFalse);
      await app.tap(BusinessHoursKeys.openSwitch(_monday));
      expect(_saveEnabled(tester), isTrue);
    });

    testWidgets('営業時間がまだ決まっていない（空）ときは、すべての曜日が定休日。変えれば保存できる', (
      tester,
    ) async {
      final app = await _openHours(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          hours: BusinessHours.allClosed,
        ),
      );

      for (var weekday = _monday; weekday <= DateTime.sunday; weekday++) {
        expect(
          find.byKey(BusinessHoursKeys.regularHoliday(weekday)),
          findsOneWidget,
        );
      }
      expect(_saveEnabled(tester), isFalse);
      await app.tap(BusinessHoursKeys.openSwitch(_monday));
      expect(_saveEnabled(tester), isTrue);
    });
  });

  group('入力', () {
    testWidgets('スイッチをオンにすると、既定の時刻（10:00〜19:00）の選択が出る', (tester) async {
      final app = await _openHours(tester);

      await app.tap(BusinessHoursKeys.openSwitch(_monday));

      expect(
        find.byKey(BusinessHoursKeys.regularHoliday(_monday)),
        findsNothing,
      );
      expect(_textIn(BusinessHoursKeys.openTime(_monday), '10:00'), findsOne);
      expect(_textIn(BusinessHoursKeys.closeTime(_monday), '19:00'), findsOne);
    });

    for (final (name, resumedAt) in [
      // 既定の今（日本時間 2026-11-12 9:00）と同じ日。
      ('日付が変わっていなくても', DateTime.utc(2026, 11, 12, 0, 30)),
      // 日本時間 2026-11-13 0:30。休業日の一覧は求め直す。
      ('日付が変わっていても', DateTime.utc(2026, 11, 12, 15, 30)),
    ]) {
      testWidgets('前面に戻ったとき、$name、編集している営業時間を消さない（#274）', (tester) async {
        final app = await _openHours(tester);
        await app.tap(BusinessHoursKeys.openSwitch(_monday));
        expect(find.byKey(BusinessHoursKeys.openTime(_monday)), findsOne);

        app.clock.current = resumedAt;
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(find.byKey(BusinessHoursKeys.openTime(_monday)), findsOne);
        expect(_saveEnabled(tester), isTrue);
      });
    }

    testWidgets('時刻は 30 分単位の選択肢からしか選べない', (tester) async {
      await _openHours(tester);

      await tester.tap(find.byKey(BusinessHoursKeys.openTime(_tuesday)));
      await tester.pumpAndSettle();

      final items = tester
          .widgetList<DropdownMenuItem<JstTime>>(
            find.byType(DropdownMenuItem<JstTime>),
          )
          .map((item) => item.value!)
          .toSet();
      expect(items, isNotEmpty);
      expect(items.every((time) => time.minute % 30 == 0), isTrue);
      expect(
        find.byKey(BusinessHoursKeys.timeOption(const JstTime(10, 30))),
        findsOneWidget,
      );
    });

    testWidgets('開始・終了の時刻を選び直せる', (tester) async {
      await _openHours(tester);

      await _selectTime(
        tester,
        BusinessHoursKeys.openTime(_tuesday),
        const JstTime(9, 30),
      );
      await _selectTime(
        tester,
        BusinessHoursKeys.closeTime(_tuesday),
        const JstTime(20, 0),
      );

      expect(_textIn(BusinessHoursKeys.openTime(_tuesday), '9:30'), findsOne);
      expect(_textIn(BusinessHoursKeys.closeTime(_tuesday), '20:00'), findsOne);
    });

    testWidgets('定休日に 30 分単位でない時刻が入っていても、ほかの変更を保存できる。営業にすると、その時刻のままでは保存できない', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(
        hours: seedBusinessHours.withDay(
          _monday,
          const DayHours(
            isOpen: false,
            openTime: JstTime(10, 15),
            closeTime: JstTime(19, 0),
          ),
        ),
      );
      final app = await _openHours(tester, storeSettings: storeSettings);

      await app.tap(BusinessHoursKeys.openSwitch(_tuesday));
      expect(_saveEnabled(tester), isTrue);

      await app.tap(BusinessHoursKeys.openSwitch(_monday));
      expect(_textIn(BusinessHoursKeys.openTime(_monday), '10:15'), findsOne);
      expect(_saveEnabled(tester), isFalse);

      await _selectTime(
        tester,
        BusinessHoursKeys.openTime(_monday),
        const JstTime(10, 30),
      );
      expect(_saveEnabled(tester), isTrue);
    });

    testWidgets('終了時刻が開始時刻と同じか前のときは、「保存する」を押せない', (tester) async {
      await _openHours(tester);

      await _selectTime(
        tester,
        BusinessHoursKeys.closeTime(_tuesday),
        const JstTime(10, 0),
      );
      expect(_saveEnabled(tester), isFalse);

      await _selectTime(
        tester,
        BusinessHoursKeys.closeTime(_tuesday),
        const JstTime(9, 30),
      );
      expect(_saveEnabled(tester), isFalse);

      // その曜日を定休日にすれば、保存できる。
      await tester.tap(find.byKey(BusinessHoursKeys.openSwitch(_tuesday)));
      await tester.pumpAndSettle();
      expect(_saveEnabled(tester), isTrue);
    });
  });

  group('保存', () {
    testWidgets('保存すると、元の画面のまま画面下部に「保存しました」が出る', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await _openHours(tester, storeSettings: storeSettings);

      await app.tap(BusinessHoursKeys.openSwitch(_monday));
      await _selectTime(
        tester,
        BusinessHoursKeys.closeTime(_monday),
        const JstTime(15, 0),
      );
      await app.tap(BusinessHoursKeys.save);

      expect(storeSettings.writes, ['saveSchedule']);
      expect(
        storeSettings.businessHours.value.byWeekday[_monday],
        const DayHours(
          isOpen: true,
          openTime: JstTime(10, 0),
          closeTime: JstTime(15, 0),
        ),
      );
      expect(_textIn(WriteFeedbackKeys.succeeded, '保存しました'), findsOne);
      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackBar.backgroundColor, AppColors.ink);
      expect(app.location, AppRoutes.staffSchedule);
      expect(_textIn(BusinessHoursKeys.closeTime(_monday), '15:00'), findsOne);
      // 保存したので、変更はなく、押せない（#281 要件 14）。
      expect(_saveEnabled(tester), isFalse);
    });

    testWidgets('保存の処理中は、ボタンを押せず進行表示が出る。二度押しでも 1 回だけ保存する', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository()
        ..writeGate = Completer<void>();
      final app = await _openHours(tester, storeSettings: storeSettings);
      await app.tap(BusinessHoursKeys.openSwitch(_monday));

      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();

      expect(find.byKey(BusinessHoursKeys.saving), findsOneWidget);
      expect(_saveEnabled(tester), isFalse);
      expect(_switchEnabled(tester, _monday), isFalse);
      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();
      expect(storeSettings.writes, ['saveSchedule']);

      storeSettings.writeGate!.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(BusinessHoursKeys.saving), findsNothing);
      expect(_saveEnabled(tester), isFalse);
      expect(_switchEnabled(tester, _monday), isTrue);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('保存に失敗したら、書き込みの失敗の表示を出し、入力した内容を消さない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository()
        ..nextWriteError = const WriteNetworkException();
      final app = await _openHours(tester, storeSettings: storeSettings);

      await app.tap(BusinessHoursKeys.openSwitch(_monday));
      await app.tap(BusinessHoursKeys.save);

      expect(
        _textIn(
          WriteFeedbackKeys.failed,
          '保存できませんでした。通信状況を確認して、もう一度お試しください',
        ),
        findsOneWidget,
      );
      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackBar.backgroundColor, AppColors.danger);
      expect(app.location, AppRoutes.staffSchedule);
      // 入力した内容（月曜を営業にした）は残っていて、保存し直せる。
      expect(find.byKey(BusinessHoursKeys.openTime(_monday)), findsOneWidget);
      expect(storeSettings.businessHours.value, seedBusinessHours);
      expect(_saveEnabled(tester), isTrue);
    });

    testWidgets('失敗の表示が出ている間も、「保存する」をすぐに押し直せる（#53）', (tester) async {
      final storeSettings = FakeStoreSettingsRepository()
        ..nextWriteError = const WriteNetworkException();
      final app = await _openHours(tester, storeSettings: storeSettings);
      await app.tap(BusinessHoursKeys.openSwitch(_monday));

      await app.tap(BusinessHoursKeys.save);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);

      // 表示が消えるのを待たずに押す。表示はボタンに重ならない。
      await app.tap(BusinessHoursKeys.save);

      expect(storeSettings.writes, ['saveSchedule', 'saveSchedule']);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('認証の失効で保存できなかったら、D-11 のダイアログを出し、ボタンでログアウトしてログイン画面に移す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository()
        ..nextWriteError = const WriteSessionExpiredException();
      final app = await _openHours(tester, storeSettings: storeSettings);
      await app.tap(BusinessHoursKeys.openSwitch(_monday));

      await app.tap(BusinessHoursKeys.save);
      await acceptSessionExpired(app);

      expect(app.auth.calls, contains('signOut'));
      expect(app.location, AppRoutes.login);
    });

    testWidgets('保存の間に画面を離れても、認証の失効なら移った先で D-11 を出し、ボタンでログアウトする（#87 要件 36）', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository()
        ..writeGate = Completer<void>();
      final app = await _openHours(tester, storeSettings: storeSettings);
      await app.tap(BusinessHoursKeys.openSwitch(_monday));

      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();
      // 処理中は下のタブ・戻るでは離れない（#281 要件 17）ので、Web のブラウザの
      // 戻るや URL の入力と同じく、行き先を直接開いて離れる（要件 18）。
      await app.open(AppRoutes.staffReservations);
      expect(app.location, AppRoutes.staffReservations);
      storeSettings
        ..nextWriteError = const WriteSessionExpiredException()
        ..writeGate!.complete();
      await tester.pumpAndSettle();

      expect(app.location, AppRoutes.staffReservations);
      await acceptSessionExpired(app);

      expect(app.auth.calls, contains('signOut'));
      expect(app.location, AppRoutes.login);
    });

    testWidgets('ほかの端末で設定が変わったら、変えていない曜日は新しい設定を出し、変えた曜日の入力は消さない（#281 要件 10）', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      await _openHours(tester, storeSettings: storeSettings);

      final changed = seedBusinessHours.withDay(
        _tuesday,
        const DayHours(
          isOpen: true,
          openTime: JstTime(11, 0),
          closeTime: JstTime(19, 0),
        ),
      );
      storeSettings.businessHours.emit(changed);
      await tester.pumpAndSettle();
      expect(_textIn(BusinessHoursKeys.openTime(_tuesday), '11:00'), findsOne);

      await tester.tap(find.byKey(BusinessHoursKeys.openSwitch(_monday)));
      await tester.pumpAndSettle();
      storeSettings.businessHours.emit(seedBusinessHours);
      await tester.pumpAndSettle();

      expect(find.byKey(BusinessHoursKeys.openTime(_monday)), findsOneWidget);
      expect(_textIn(BusinessHoursKeys.openTime(_tuesday), '10:00'), findsOne);
    });
  });

  group('閉じている途中に、もう一度開いたとき（#271）', () {
    /// 下のタブで、A-07 の「保存せずに移動」で管理者のホームに移り、閉じるアニメーションが
    /// 終わる前に、下のタブで営業時間・予約枠をもう一度開く。
    Future<void> reopenWhileClosing(WidgetTester tester, AppHarness app) async {
      await app.tap(AppTabKeys.staffHome);
      await tester.tap(find.byKey(UnsavedChangesDialog.discardKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(app.location, AppRoutes.staffHome);
      await tester.tap(find.byKey(AppTabKeys.staffSchedule));
      await tester.pumpAndSettle();
    }

    testWidgets('前の画面の入力を引き継がず、保存済みの営業時間で開く', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await _openHours(tester, storeSettings: storeSettings);
      await app.tap(BusinessHoursKeys.openSwitch(_monday));
      expect(find.byKey(BusinessHoursKeys.openTime(_monday)), findsOneWidget);

      await reopenWhileClosing(tester, app);

      expect(app.location, AppRoutes.staffSchedule);
      expect(find.byKey(BusinessHoursKeys.openTime(_monday)), findsNothing);
      // 引き継いだ変更はないので、押せない。
      expect(_saveEnabled(tester), isFalse);
    });

    testWidgets('開き直した画面で編集した営業時間を保存する', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await _openHours(tester, storeSettings: storeSettings);
      await app.tap(BusinessHoursKeys.openSwitch(_tuesday));

      await reopenWhileClosing(tester, app);
      await app.tap(BusinessHoursKeys.openSwitch(_monday));
      await app.tap(BusinessHoursKeys.save);

      expect(
        storeSettings.businessHours.value,
        seedBusinessHours.withDay(
          _monday,
          const DayHours(
            isOpen: true,
            openTime: JstTime(10, 0),
            closeTime: JstTime(19, 0),
          ),
        ),
      );
    });
  });
}
