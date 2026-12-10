import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_section.dart';
import 'package:reservation_app/features/store_settings/presentation/closed_days_section.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/session_expired.dart';

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

// 既定の今日は 2026-11-12（木）。
const _today = JstDate(2026, 11, 12);
const _nov25 = JstDate(2026, 11, 25);
const _dec30 = JstDate(2026, 12, 30);

/// スタッフでログインして、営業時間・予約枠の画面（臨時休業の欄がある）を開く。
Future<AppHarness> _openClosedDays(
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

/// [date] の行の削除のボタンの、ゴミ箱のアイコン（[AppIcon]）の色。
///
/// 大きさと色は渡さず、`IconButton` の `IconTheme`（押せる・押せないで変わる）から取る。
Color? _removeIconColor(WidgetTester tester, JstDate date) {
  final icon = find.descendant(
    of: find.byKey(ClosedDaysKeys.remove(date)),
    matching: find.byType(AppIcon),
  );
  expect(tester.widget<AppIcon>(icon).glyph, AppIconGlyph.trash);
  return IconTheme.of(tester.element(icon)).color;
}

bool _enabled(WidgetTester tester, Key key) {
  final widget = tester.widget(find.byKey(key));
  return switch (widget) {
    ButtonStyleButton(:final onPressed) => onPressed != null,
    AppOutlinedButton(:final onPressed, :final busy) =>
      onPressed != null && !busy,
    IconButton(:final onPressed) => onPressed != null,
    _ => throw StateError('ボタンではありません: $widget'),
  };
}

/// 画面のスクロール（一覧は、営業時間・予約枠の画面の中にある）。
final Finder _page = find.byType(SingleChildScrollView);

/// 一覧の行の文言を、上から順に並べる。
List<String> _rowLabels(WidgetTester tester) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.byKey(ClosedDaysKeys.list),
        matching: find.byType(Text),
      ),
    )
    .map((text) => text.data!)
    .toList();

/// 日付の選択で [day] 日を選んで「OK」を押す。
Future<void> _pickDay(WidgetTester tester, int day) async {
  await tester.tap(
    find.descendant(
      of: find.byType(DatePickerDialog),
      matching: find.text('$day'),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

void main() {
  group('表示', () {
    testWidgets('欄の見出し「臨時休業」と「休業日を追加」、今日以降の休業日を早い順に出す', (tester) async {
      await _openClosedDays(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {_dec30, _nov25, _today, _today.addDays(-1)},
        ),
      );

      expect(find.text('臨時休業'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(ClosedDaysKeys.add),
          matching: find.text('休業日を追加'),
        ),
        findsOneWidget,
      );
      // 過ぎた休業日（昨日）は出さない。
      expect(_rowLabels(tester), [
        '11/12（木）',
        '11/25（水）',
        '12/30（水）',
      ]);
      expect(find.byKey(ClosedDaysKeys.remove(_nov25)), findsOneWidget);
    });

    testWidgets('削除のボタンには「○を削除」の説明（読み上げ）が付く', (tester) async {
      await _openClosedDays(
        tester,
        storeSettings: FakeStoreSettingsRepository(closedDates: {_nov25}),
      );

      expect(find.byTooltip('11/25（水）を削除'), findsOneWidget);
    });

    testWidgets('今年でない休業日には年を付ける（来年の同じ月日と見分けられる、#106）', (tester) async {
      const nextYearNov12 = JstDate(2027, 11, 12);
      await _openClosedDays(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {_nov25, nextYearNov12},
        ),
      );

      expect(_rowLabels(tester), ['11/25（水）', '2027/11/12（金）']);
      expect(find.byTooltip('2027/11/12（金）を削除'), findsOneWidget);
    });

    testWidgets('休業日がない（空）ときは、一覧に何も出さず、追加できる', (tester) async {
      await _openClosedDays(tester);

      expect(find.byKey(ClosedDaysKeys.list), findsOneWidget);
      expect(_rowLabels(tester), isEmpty);
      expect(_enabled(tester, ClosedDaysKeys.add), isTrue);
    });

    testWidgets('読み込み中は、一覧の部分に進行表示を出す', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.closed.hold = true;
      await _openClosedDays(
        tester,
        storeSettings: storeSettings,
        settle: false,
      );

      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
      expect(find.byKey(ClosedDaysKeys.list), findsNothing);
      // 一覧を読めていない間は、足せない（#281 要件 3）。
      expect(_enabled(tester, ClosedDaysKeys.add), isFalse);
    });

    testWidgets('読み込みに失敗したら「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25});
      storeSettings.closed.error = StateError('読めない');
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      expect(find.text('読み込めませんでした'), findsOneWidget);
      expect(find.byKey(ClosedDaysKeys.list), findsNothing);
      expect(_enabled(tester, ClosedDaysKeys.add), isFalse);

      storeSettings.closed.error = null;
      await app.tap(AsyncSectionKeys.retry);

      expect(_rowLabels(tester), ['11/25（水）']);
    });
  });

  group('追加（#281 要件 1・2・5）', () {
    testWidgets('日付を選ぶと一覧に入るだけで保存せず、「保存する」で保存して「保存しました」が出る', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_dec30});
      final app = await _openClosedDays(tester, storeSettings: storeSettings);
      expect(_enabled(tester, BusinessHoursKeys.save), isFalse);

      await app.tap(ClosedDaysKeys.add);
      await _pickDay(tester, 25);

      // 保存済みの日と同じ形の行で、日付の順に入る。
      expect(_rowLabels(tester), ['11/25（水）', '12/30（水）']);
      expect(storeSettings.writes, isEmpty);
      expect(storeSettings.closed.value, {_dec30});
      expect(find.byType(SnackBar), findsNothing);
      expect(_enabled(tester, BusinessHoursKeys.save), isTrue);

      await app.tap(BusinessHoursKeys.save);

      expect(storeSettings.writes, ['saveSchedule']);
      expect(storeSettings.closed.value, {_nov25, _dec30});
      expect(_rowLabels(tester), ['11/25（水）', '12/30（水）']);
      expect(
        find.descendant(
          of: find.byKey(WriteFeedbackKeys.succeeded),
          matching: find.text('保存しました'),
          matchRoot: true,
        ),
        findsOneWidget,
      );
      expect(_enabled(tester, BusinessHoursKeys.save), isFalse);
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('日付の選択は今日から始まり、過去の日付は選べない', (tester) async {
      final app = await _openClosedDays(tester);

      await app.tap(ClosedDaysKeys.add);

      final dialog = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(dialog.firstDate, DateTime(2026, 11, 12));
      expect(dialog.currentDate, isNotNull);
      expect(dialog.initialDate, DateTime(2026, 11, 12));
    });

    testWidgets('日付の選択をやめたら、何も変えない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.add);
      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();

      expect(_rowLabels(tester), isEmpty);
      expect(_enabled(tester, BusinessHoursKeys.save), isFalse);
      expect(storeSettings.writes, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('開いたまま日本時間の 0 時をまたぐと、過ぎた日は一覧から外れ、日付の選択も新しい今日から始まる', (
      tester,
    ) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _staff),
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {_today, _nov25},
        ),
        // 日本時間 2026-11-12 23:50。
        now: DateTime.utc(2026, 11, 12, 14, 50),
      );
      await app.open(AppRoutes.staffSchedule);
      expect(_rowLabels(tester), ['11/12（木）', '11/25（水）']);

      // 日本時間 2026-11-13 0:00 を過ぎる。
      app.clock.current = DateTime.utc(2026, 11, 12, 15, 0, 1);
      await tester.pump(const Duration(minutes: 10));
      await tester.pumpAndSettle();

      expect(_rowLabels(tester), ['11/25（水）']);
      await app.tap(ClosedDaysKeys.add);
      expect(
        tester
            .widget<DatePickerDialog>(find.byType(DatePickerDialog))
            .firstDate,
        DateTime(2026, 11, 13),
      );
    });

    testWidgets('前面に戻ったとき、日付が変わっていたら、タイマーを待たずに過ぎた日を一覧から外す（#274）', (
      tester,
    ) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _staff),
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {_today, _nov25},
        ),
        // 日本時間 2026-11-12 23:50。
        now: DateTime.utc(2026, 11, 12, 14, 50),
      );
      await app.open(AppRoutes.staffSchedule);
      expect(_rowLabels(tester), ['11/12（木）', '11/25（水）']);

      // スリープ中にタイマーが進まず、日本時間 11-13 0:30 になっていた。
      app.clock.current = DateTime.utc(2026, 11, 12, 15, 30);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(_rowLabels(tester), ['11/25（水）']);
    });

    testWidgets('前面に戻ったとき、日付が変わっていなければ、一覧はそのまま（#274）', (tester) async {
      final app = await _openClosedDays(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {_today, _nov25},
        ),
      );
      expect(_rowLabels(tester), ['11/12（木）', '11/25（水）']);

      app.clock.current = _today.at(const JstTime(9, 30));
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      // 読み込み中にもならない。
      expect(find.byKey(AsyncSectionKeys.loading), findsNothing);
      expect(_rowLabels(tester), ['11/12（木）', '11/25（水）']);
    });

    testWidgets('「保存する」の処理中は、追加と削除のボタンを押せず、進行表示は「保存する」に出る', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_dec30})
        ..writeGate = Completer<void>();
      final app = await _openClosedDays(tester, storeSettings: storeSettings);
      final enabledColor = _removeIconColor(tester, _dec30);

      await app.tap(ClosedDaysKeys.add);
      await _pickDay(tester, 25);
      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();
      // 進行表示が回り続けるので、色の切り替えの動きだけを待つ。
      await tester.pump(const Duration(seconds: 1));

      expect(find.byKey(BusinessHoursKeys.saving), findsOneWidget);
      expect(_enabled(tester, ClosedDaysKeys.add), isFalse);
      expect(_enabled(tester, ClosedDaysKeys.remove(_nov25)), isFalse);
      expect(_enabled(tester, ClosedDaysKeys.remove(_dec30)), isFalse);
      // 押せないときは、ゴミ箱のアイコンの色も押せないときの色に変わる。
      expect(_removeIconColor(tester, _dec30), isNot(enabledColor));

      storeSettings.writeGate!.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(BusinessHoursKeys.saving), findsNothing);
      expect(_enabled(tester, ClosedDaysKeys.add), isTrue);
      expect(_enabled(tester, ClosedDaysKeys.remove(_dec30)), isTrue);
      expect(_removeIconColor(tester, _dec30), enabledColor);
    });

    testWidgets('保存に失敗したら、書き込みの失敗の表示を出し、足した日を残す', (tester) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_dec30})
        ..nextWriteError = const WriteNetworkException();
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.add);
      await _pickDay(tester, 25);
      await app.tap(BusinessHoursKeys.save);

      expect(
        find.text('保存できませんでした。通信状況を確認して、もう一度お試しください'),
        findsOneWidget,
      );
      expect(storeSettings.closed.value, {_dec30});
      expect(_rowLabels(tester), ['11/25（水）', '12/30（水）']);
      expect(app.location, AppRoutes.staffSchedule);
      expect(_enabled(tester, ClosedDaysKeys.add), isTrue);
      expect(_enabled(tester, BusinessHoursKeys.save), isTrue);
    });
  });

  group('削除（#281 要件 1・2・5・6）', () {
    testWidgets('削除のボタンで一覧から外れるだけで保存せず、「保存する」で保存する', (tester) async {
      final storeSettings = FakeStoreSettingsRepository(
        closedDates: {_nov25, _dec30},
      );
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.remove(_nov25));

      expect(_rowLabels(tester), ['12/30（水）']);
      expect(storeSettings.writes, isEmpty);
      expect(find.byType(SnackBar), findsNothing);

      await app.tap(BusinessHoursKeys.save);

      expect(storeSettings.writes, ['saveSchedule']);
      expect(storeSettings.closed.value, {_dec30});
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('足して保存していない日を削除すると、足す前に戻り、「保存する」を押せない', (
      tester,
    ) async {
      final app = await _openClosedDays(
        tester,
        storeSettings: FakeStoreSettingsRepository(closedDates: {_dec30}),
      );

      await app.tap(ClosedDaysKeys.add);
      await _pickDay(tester, 25);
      await app.tap(ClosedDaysKeys.remove(_nov25));

      expect(_rowLabels(tester), ['12/30（水）']);
      expect(_enabled(tester, BusinessHoursKeys.save), isFalse);
    });

    testWidgets('失敗の表示が出ている間も、一覧のいちばん下の行の削除をすぐに押せる（#56）', (
      tester,
    ) async {
      // 一覧が画面からはみ出す数の休業日（12 月 1 日〜20 日）。
      final dates = {
        for (var day = 1; day <= 20; day++) JstDate(2026, 12, day),
      };
      const last = JstDate(2026, 12, 20);
      final storeSettings = FakeStoreSettingsRepository(closedDates: dates)
        ..nextWriteError = const WriteNetworkException();
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.remove(const JstDate(2026, 12, 1)));
      await app.tap(BusinessHoursKeys.save);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);

      // 表示が消えるのを待たずに、一覧を最後までスクロールして押す。
      await tester.drag(_page, const Offset(0, -3000));
      await tester.pumpAndSettle();
      final failed = tester.getRect(find.byType(SnackBar));
      final remove = tester.getRect(find.byKey(ClosedDaysKeys.remove(last)));
      expect(remove.bottom, lessThanOrEqualTo(failed.top));
      await tester.tap(find.byKey(ClosedDaysKeys.remove(last)));
      await tester.pumpAndSettle();

      expect(find.byKey(ClosedDaysKeys.row(last)), findsNothing);
      await app.tap(BusinessHoursKeys.save);
      expect(storeSettings.writes, ['saveSchedule', 'saveSchedule']);
      expect(
        storeSettings.closed.value,
        dates.difference({
          const JstDate(2026, 12, 1),
          last,
        }),
      );
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('保存し直してまた失敗しても、いちばん下の行は通知の上に出たままで、スクロールし直さずに押せる（#56）', (
      tester,
    ) async {
      final dates = {
        for (var day = 1; day <= 20; day++) JstDate(2026, 12, day),
      };
      const first = JstDate(2026, 12, 1);
      const last = JstDate(2026, 12, 20);
      final storeSettings = FakeStoreSettingsRepository(closedDates: dates)
        ..nextWriteError = const WriteNetworkException();
      final app = await _openClosedDays(tester, storeSettings: storeSettings);
      final remove = find.byKey(ClosedDaysKeys.remove(last));

      await app.tap(ClosedDaysKeys.remove(first));
      await app.tap(BusinessHoursKeys.save);
      await tester.drag(_page, const Offset(0, -3000));
      await tester.pumpAndSettle();

      // 保存し直して、また失敗する。
      storeSettings.nextWriteError = const WriteNetworkException();
      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();
      // 通知が替わる間も、最後の行は通知に隠れない。
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          tester.getRect(remove).bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(SnackBar).last).top),
        );
      }
      await tester.pumpAndSettle();

      // スクロールし直さずに、押せる。
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.byKey(ClosedDaysKeys.row(last)), findsNothing);
      await app.tap(BusinessHoursKeys.save);

      expect(storeSettings.writes, [
        for (var i = 0; i < 3; i++) 'saveSchedule',
      ]);
      expect(storeSettings.closed.value, dates.difference({first, last}));
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('書き込みのエラーでない失敗でも、書き込みの失敗の表示を出し、また押せるようになる', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25})
        ..nextWriteError = const FormatException('想定していない失敗');
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.remove(_nov25));
      await app.tap(BusinessHoursKeys.save);

      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(_enabled(tester, ClosedDaysKeys.add), isTrue);
      expect(_enabled(tester, BusinessHoursKeys.save), isTrue);
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('認証の失効で書けなかったら、D-11 のダイアログを出し、ボタンでログアウトしてログイン画面に移す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25})
        ..nextWriteError = const WriteSessionExpiredException();
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.remove(_nov25));
      await app.tap(BusinessHoursKeys.save);
      await acceptSessionExpired(app);

      expect(app.auth.calls, contains('signOut'));
      expect(app.location, AppRoutes.login);
    });

    testWidgets('書き込みの間に画面を離れても、認証の失効なら移った先で D-11 を出し、ボタンでログアウトする（#87 要件 36）', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25})
        ..writeGate = Completer<void>();
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.remove(_nov25));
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
  });
}
