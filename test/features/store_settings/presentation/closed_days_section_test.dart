import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/store_settings/presentation/closed_days_section.dart';
import 'package:reservation_app/features/store_settings/presentation/store_settings_providers.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/fixed_clock.dart';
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
///
/// [settle] が `false` のときは、進行表示が回り続けるので、閉じる動きだけを待つ。
Future<void> _pickDay(
  WidgetTester tester,
  int day, {
  bool settle = true,
}) async {
  await tester.tap(
    find.descendant(
      of: find.byType(DatePickerDialog),
      matching: find.text('$day'),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
}

/// 確認を出さない（予約がないので呼ばれない）。呼ばれたら失敗にする。
Future<bool> _neverConfirm(int count) => throw StateError('予約がないので、確認は出ないはず');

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
    });

    testWidgets('読み込みに失敗したら「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25});
      storeSettings.closed.error = StateError('読めない');
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      expect(find.text('読み込めませんでした'), findsOneWidget);
      expect(find.byKey(ClosedDaysKeys.list), findsNothing);

      storeSettings.closed.error = null;
      await app.tap(AsyncSectionKeys.retry);

      expect(_rowLabels(tester), ['11/25（水）']);
    });
  });

  group('追加', () {
    testWidgets('日付を選ぶと休業日に追加され、元の画面のまま「保存しました」が出る', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.add);
      await _pickDay(tester, 25);

      expect(storeSettings.writes, ['addClosedDate:2026-11-25']);
      expect(_rowLabels(tester), ['11/25（水）']);
      expect(
        find.descendant(
          of: find.byKey(WriteFeedbackKeys.succeeded),
          matching: find.text('保存しました'),
          matchRoot: true,
        ),
        findsOneWidget,
      );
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

    testWidgets('日付の選択をやめたら、何も書かない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.add);
      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();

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

    testWidgets('処理中は、追加と削除のボタンを押せず、進行表示が出る', (tester) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_dec30})
        ..writeGate = Completer<void>();
      final app = await _openClosedDays(tester, storeSettings: storeSettings);
      final enabledColor = _removeIconColor(tester, _dec30);

      await app.tap(ClosedDaysKeys.add);
      await _pickDay(tester, 25, settle: false);

      expect(find.byKey(ClosedDaysKeys.adding), findsOneWidget);
      expect(_enabled(tester, ClosedDaysKeys.add), isFalse);
      expect(_enabled(tester, ClosedDaysKeys.remove(_dec30)), isFalse);
      // 押せないときは、ゴミ箱のアイコンの色も押せないときの色に変わる。
      expect(_removeIconColor(tester, _dec30), isNot(enabledColor));

      storeSettings.writeGate!.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(ClosedDaysKeys.adding), findsNothing);
      expect(_enabled(tester, ClosedDaysKeys.add), isTrue);
      expect(_enabled(tester, ClosedDaysKeys.remove(_dec30)), isTrue);
      expect(_removeIconColor(tester, _dec30), enabledColor);
    });

    testWidgets('追加に失敗したら、書き込みの失敗の表示を出し、一覧は変わらない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_dec30})
        ..nextWriteError = const WriteNetworkException();
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.add);
      await _pickDay(tester, 25);

      expect(
        find.text('保存できませんでした。通信状況を確認して、もう一度お試しください'),
        findsOneWidget,
      );
      expect(_rowLabels(tester), ['12/30（水）']);
      expect(app.location, AppRoutes.staffSchedule);
      expect(_enabled(tester, ClosedDaysKeys.add), isTrue);
    });
  });

  group('削除', () {
    testWidgets('削除のボタンで休業日から外れ、「保存しました」が出る', (tester) async {
      final storeSettings = FakeStoreSettingsRepository(
        closedDates: {_nov25, _dec30},
      );
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.remove(_nov25));

      expect(storeSettings.writes, ['removeClosedDate:2026-11-25']);
      expect(_rowLabels(tester), ['12/30（水）']);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('削除に失敗したら、書き込みの失敗の表示を出し、一覧は変わらない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25})
        ..nextWriteError = const WriteNetworkException();
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.remove(_nov25));

      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(_rowLabels(tester), ['11/25（水）']);
    });

    testWidgets('失敗の表示が出ている間も、一覧のいちばん下の行の削除をすぐに押し直せる（#56）', (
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

      await tester.drag(_page, const Offset(0, -2000));
      await tester.pumpAndSettle();
      await app.tap(ClosedDaysKeys.remove(last));
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);

      // 表示が消えるのを待たずに、一覧を最後までスクロールして押し直す。
      await tester.drag(_page, const Offset(0, -500));
      await tester.pumpAndSettle();
      final failed = tester.getRect(find.byType(SnackBar));
      final remove = tester.getRect(find.byKey(ClosedDaysKeys.remove(last)));
      expect(remove.bottom, lessThanOrEqualTo(failed.top));
      await tester.tap(find.byKey(ClosedDaysKeys.remove(last)));
      await tester.pumpAndSettle();

      expect(storeSettings.writes, [
        'removeClosedDate:2026-12-20',
        'removeClosedDate:2026-12-20',
      ]);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('押し直してまた失敗しても、いちばん下の行は通知の上に出たままで、スクロールし直さずに押せる（#56）', (
      tester,
    ) async {
      final dates = {
        for (var day = 1; day <= 20; day++) JstDate(2026, 12, day),
      };
      const last = JstDate(2026, 12, 20);
      final storeSettings = FakeStoreSettingsRepository(closedDates: dates)
        ..nextWriteError = const WriteNetworkException();
      await _openClosedDays(tester, storeSettings: storeSettings);
      final list = _page;
      final remove = find.byKey(ClosedDaysKeys.remove(last));

      await tester.drag(list, const Offset(0, -2000));
      await tester.pumpAndSettle();
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tester.drag(list, const Offset(0, -500));
      await tester.pumpAndSettle();

      // 押し直して、また失敗する。
      storeSettings.nextWriteError = const WriteNetworkException();
      await tester.tap(remove);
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

      // スクロールし直さずに、もう一度押せる。
      await tester.tap(remove);
      await tester.pumpAndSettle();

      expect(storeSettings.writes, [
        for (var i = 0; i < 3; i++) 'removeClosedDate:2026-12-20',
      ]);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('書き込みのエラーでない失敗でも、書き込みの失敗の表示を出し、また押せるようになる', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25})
        ..nextWriteError = const FormatException('想定していない失敗');
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.remove(_nov25));

      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(_enabled(tester, ClosedDaysKeys.add), isTrue);
      expect(_enabled(tester, ClosedDaysKeys.remove(_nov25)), isTrue);
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('認証の失効で書けなかったら、D-11 のダイアログを出し、ボタンでログアウトしてログイン画面に移す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov25})
        ..nextWriteError = const WriteSessionExpiredException();
      final app = await _openClosedDays(tester, storeSettings: storeSettings);

      await app.tap(ClosedDaysKeys.remove(_nov25));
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

      await tester.ensureVisible(find.byKey(ClosedDaysKeys.remove(_nov25)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ClosedDaysKeys.remove(_nov25)));
      await tester.pump();
      await app.tap(AppTabKeys.staffReservations);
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

  group('ClosedDaysEditor', () {
    ProviderContainer containerWith(FakeStoreSettingsRepository repository) =>
        ProviderContainer.test(
          overrides: [
            ...fakeRepositoryOverrides(storeSettings: repository),
            // 日本時間 2026-11-12 9:00。
            clockProvider.overrideWithValue(FixedClock(defaultTestNow)),
          ],
        );

    test('「今日」は追加する時点の時計で決める（0 時をまたいだら、前日は追加しない）', () async {
      final repository = FakeStoreSettingsRepository();
      final clock = FixedClock(DateTime.utc(2026, 11, 12, 14, 50));
      final container = ProviderContainer.test(
        overrides: [
          ...fakeRepositoryOverrides(storeSettings: repository),
          clockProvider.overrideWithValue(clock),
        ],
      );
      // 日本時間 11-12 23:50 の時点で、画面の「今日」を読んでおく。
      expect(container.read(closedDaysTodayProvider), _today);
      final editor = container.read(closedDaysEditorProvider.notifier);

      // 日本時間 11-13 0:10。
      clock.current = DateTime.utc(2026, 11, 12, 15, 10);
      await editor.add(_today, confirm: _neverConfirm);

      expect(repository.writes, isEmpty);
    });

    test('過去の日付（昨日）は追加しない。今日は追加する', () async {
      final repository = FakeStoreSettingsRepository();
      final container = containerWith(repository);
      final editor = container.read(closedDaysEditorProvider.notifier);

      await editor.add(_today.addDays(-1), confirm: _neverConfirm);
      expect(repository.writes, isEmpty);

      await editor.add(_today, confirm: _neverConfirm);
      expect(repository.writes, ['addClosedDate:2026-11-12']);
    });
  });
}
