import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_option_sheet.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_section.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/session_expired.dart';

// 営業時間・予約枠の画面の「予約枠の設定」の、予約の決まりの行（#112 要件 1・3〜7、
// テスト方針 4）。選んでも画面の値が変わるだけで、画面下部の「保存する」で保存する
// （#281 要件 1・2、テストの方針 4）。

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

Future<AppHarness> _openSchedule(
  WidgetTester tester, {
  FakeStoreSettingsRepository? storeSettings,
  double textScale = 1,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _staff),
    storeSettings: storeSettings,
    textScale: textScale,
  );
  await app.open(AppRoutes.staffSchedule);
  await tester.ensureVisible(find.byKey(ScheduleKeys.cancelDeadline));
  await tester.pumpAndSettle();
  return app;
}

FakeStoreSettingsRepository _settingsWith(int hour) =>
    FakeStoreSettingsRepository(
      rules: const BookingRules(
        slotIntervalMinutes: 60,
        bookingDaysAhead: 90,
        sameDayCutoffHours: 3,
      ).copyWith(customerCancelDeadlineHour: hour),
    );

/// 画面下部の「保存する」を押せるか。
bool _saveEnabled(WidgetTester tester) =>
    tester
        .widget<ButtonStyleButton>(find.byKey(BusinessHoursKeys.save))
        .onPressed !=
    null;

String? _value(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(ScheduleKeys.cancelDeadlineValue)).data;

void main() {
  group('表示', () {
    testWidgets('「同時に受け付ける人数」の下に「キャンセル受付期限」の行があり、今の値を出す', (tester) async {
      await _openSchedule(tester, storeSettings: _settingsWith(18));

      expect(
        find.descendant(
          of: find.byKey(ScheduleKeys.cancelDeadline),
          matching: find.text('キャンセル受付期限'),
        ),
        findsOneWidget,
      );
      expect(_value(tester), '前日18時');
      expect(
        tester.getTopLeft(find.byKey(ScheduleKeys.cancelDeadline)).dy,
        greaterThan(
          tester.getTopLeft(find.byKey(ScheduleKeys.capacityValue)).dy,
        ),
      );
    });

    testWidgets('設定がないときは「前日24時」と出す', (tester) async {
      await _openSchedule(tester);

      expect(_value(tester), '前日24時');
    });

    testWidgets('行は 44×44 以上で押せ、読み上げでは名前と値を読む', (tester) async {
      final semantics = tester.ensureSemantics();
      await _openSchedule(tester);

      final size = tester.getSize(find.byKey(ScheduleKeys.cancelDeadline));
      expect(size.height, greaterThanOrEqualTo(AppSizes.tapTarget));
      expect(size.width, greaterThanOrEqualTo(AppSizes.tapTarget));
      expect(
        tester.getSemantics(find.byKey(ScheduleKeys.cancelDeadline)),
        matchesSemantics(
          label: 'キャンセル受付期限',
          value: '前日24時',
          isButton: true,
          hasTapAction: true,
          isEnabled: true,
          hasEnabledState: true,
        ),
      );
      semantics.dispose();
    });

    testWidgets('読み込み中は、行の欄に進行表示を出し、届いたら行を出す', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.bookingRules.hold = true;
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _staff),
        storeSettings: storeSettings,
        settle: false,
      );
      app.router.go(AppRoutes.staffSchedule);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byKey(ScheduleKeys.cancelDeadline), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(ScheduleKeys.bookingRules),
          matching: find.byKey(AsyncSectionKeys.loading),
        ),
        findsOneWidget,
      );

      storeSettings.bookingRules.release();
      await tester.pumpAndSettle();

      expect(find.byKey(ScheduleKeys.cancelDeadline), findsOneWidget);
    });

    testWidgets('読み込みに失敗したら、行の欄に「再試行」を出し、再試行で読み直す', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.bookingRules.error = Exception('unavailable');
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _staff),
        storeSettings: storeSettings,
      );
      await app.open(AppRoutes.staffSchedule);

      expect(find.byKey(ScheduleKeys.cancelDeadline), findsNothing);
      final retry = find.descendant(
        of: find.byKey(ScheduleKeys.bookingRules),
        matching: find.byKey(AsyncSectionKeys.retry),
      );
      expect(retry, findsOneWidget);

      storeSettings.bookingRules.error = null;
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(find.byKey(ScheduleKeys.cancelDeadline), findsOneWidget);
    });

    testWidgets('文字の大きさ 2.0 でも、はみ出さずに出せ、シートの「キャンセル」まで動かせる', (
      tester,
    ) async {
      final app = await _openSchedule(tester, textScale: 2);

      expect(tester.takeException(), isNull);
      await app.tap(ScheduleKeys.cancelDeadline);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(AppOptionSheetKeys.cancel));
      await tester.pumpAndSettle();
      await app.tap(AppOptionSheetKeys.cancel);
      expect(find.byKey(AppOptionSheetKeys.sheet), findsNothing);
    });
  });

  group('選んで「保存する」で保存する（#112 要件 3・4、#281 要件 1・2）', () {
    testWidgets('行を押すと、題名が行の名前のシートに 5 つの選択肢が出て、今の値にチェックが付く', (
      tester,
    ) async {
      final app = await _openSchedule(tester);

      await app.tap(ScheduleKeys.cancelDeadline);

      final sheet = find.byKey(AppOptionSheetKeys.sheet);
      expect(
        find.descendant(of: sheet, matching: find.text('キャンセル受付期限')),
        findsOneWidget,
      );
      for (final (hour, label) in [
        (12, '前日12時'),
        (15, '前日15時'),
        (18, '前日18時'),
        (21, '前日21時'),
        (24, '前日24時'),
      ]) {
        expect(
          find.descendant(
            of: find.byKey(ScheduleKeys.cancelDeadlineOption(hour)),
            matching: find.text(label),
          ),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(
          of: find.byKey(ScheduleKeys.cancelDeadlineOption(24)),
          matching: find.byKey(AppOptionSheetKeys.check),
        ),
        findsOneWidget,
      );
    });

    testWidgets('選択肢を押すと、シートを閉じて行の値だけが替わる。「保存する」で保存し「保存しました」が出る', (
      tester,
    ) async {
      final storeSettings = _settingsWith(24);
      final app = await _openSchedule(tester, storeSettings: storeSettings);
      expect(_saveEnabled(tester), isFalse);

      await app.tap(ScheduleKeys.cancelDeadline);
      await app.tap(ScheduleKeys.cancelDeadlineOption(18));

      // 選んだだけでは保存しない。
      expect(find.byKey(AppOptionSheetKeys.sheet), findsNothing);
      expect(_value(tester), '前日18時');
      expect(storeSettings.writes, isEmpty);
      expect(storeSettings.bookingRules.value.customerCancelDeadlineHour, 24);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsNothing);
      expect(_saveEnabled(tester), isTrue);

      await app.tap(BusinessHoursKeys.save);

      expect(storeSettings.writes, ['saveSchedule']);
      // ほかの 3 つの設定はそのまま、4 つをまとめて書く。
      expect(
        storeSettings.bookingRules.value,
        const BookingRules(
          slotIntervalMinutes: 60,
          bookingDaysAhead: 90,
          sameDayCutoffHours: 3,
          customerCancelDeadlineHour: 18,
        ),
      );
      expect(_value(tester), '前日18時');
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
      expect(_saveEnabled(tester), isFalse);
    });

    testWidgets(
      'シートを開いている間にほかの設定が変わっても、最新の値に、キャンセル受付期限だけを差し替えて書く（PR #129 のレビュー）',
      (
        tester,
      ) async {
        final storeSettings = _settingsWith(24);
        final app = await _openSchedule(tester, storeSettings: storeSettings);

        await app.tap(ScheduleKeys.cancelDeadline);
        // 別の端末で、ほかの 3 つが変わった（間隔 60→30、期間 90→14、締切 3→なし）。
        const changed = BookingRules(
          bookingDaysAhead: 14,
          customerCancelDeadlineHour: 21,
        );
        storeSettings.bookingRules.emit(changed);
        await tester.pumpAndSettle();
        await app.tap(ScheduleKeys.cancelDeadlineOption(18));
        await app.tap(BusinessHoursKeys.save);

        expect(
          storeSettings.bookingRules.value,
          changed.copyWith(customerCancelDeadlineHour: 18),
        );
      },
    );

    testWidgets('今と同じ値を選んだら、変更にせずに閉じる（「保存する」は押せないまま）', (tester) async {
      final storeSettings = _settingsWith(24);
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(ScheduleKeys.cancelDeadline);
      await app.tap(ScheduleKeys.cancelDeadlineOption(24));

      expect(storeSettings.writes, isEmpty);
      expect(find.byKey(AppOptionSheetKeys.sheet), findsNothing);
      expect(_saveEnabled(tester), isFalse);
    });

    testWidgets('「キャンセル」では、何も保存せずに閉じる', (tester) async {
      final storeSettings = _settingsWith(24);
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(ScheduleKeys.cancelDeadline);
      await app.tap(AppOptionSheetKeys.cancel);

      expect(storeSettings.writes, isEmpty);
      expect(_value(tester), '前日24時');
    });

    testWidgets('端末の戻るでは、何も保存せずに閉じ、画面は離れない', (tester) async {
      final storeSettings = _settingsWith(24);
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(ScheduleKeys.cancelDeadline);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byKey(AppOptionSheetKeys.sheet), findsNothing);
      expect(storeSettings.writes, isEmpty);
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('保存の処理中は行を押せず、進行表示は「保存する」にだけ出す（#281 要件 15）', (
      tester,
    ) async {
      final storeSettings = _settingsWith(24)..writeGate = Completer<void>();
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(ScheduleKeys.cancelDeadline);
      await app.tap(ScheduleKeys.cancelDeadlineOption(12));
      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();

      expect(find.byKey(BusinessHoursKeys.saving), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(ScheduleKeys.bookingRules),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing,
      );
      await tester.tap(
        find.byKey(ScheduleKeys.cancelDeadline),
        warnIfMissed: false,
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(AppOptionSheetKeys.sheet), findsNothing);

      storeSettings.writeGate!.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(BusinessHoursKeys.saving), findsNothing);
      expect(storeSettings.writes, ['saveSchedule']);
      expect(_value(tester), '前日12時');
    });

    testWidgets('保存に失敗したら、書き込みの失敗の表示を出し、選んだ値を残す（#281 要件 14）', (
      tester,
    ) async {
      final storeSettings = _settingsWith(24)
        ..nextWriteError = const WriteNetworkException();
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(ScheduleKeys.cancelDeadline);
      await app.tap(ScheduleKeys.cancelDeadlineOption(12));
      await app.tap(BusinessHoursKeys.save);

      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(_value(tester), '前日12時');
      expect(storeSettings.bookingRules.value.customerCancelDeadlineHour, 24);
      expect(_saveEnabled(tester), isTrue);
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('認証の失効で書けなかったら、D-11 のダイアログを出し、ボタンでログアウトしてログイン画面に移す', (
      tester,
    ) async {
      final storeSettings = _settingsWith(24)
        ..nextWriteError = const WriteSessionExpiredException();
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(ScheduleKeys.cancelDeadline);
      await app.tap(ScheduleKeys.cancelDeadlineOption(12));
      await app.tap(BusinessHoursKeys.save);
      await acceptSessionExpired(app);

      expect(app.auth.calls, contains('signOut'));
      expect(app.location, AppRoutes.login);
    });
  });

  group('予約を受け付ける期間・当日予約の締切（#125、#112 要件 1・3・4）', () {
    String? valueOf(WidgetTester tester, Key key) =>
        tester.widget<Text>(find.byKey(key)).data;

    testWidgets('上から「同時に受け付ける人数」「予約を受け付ける期間」「当日予約の締切」「キャンセル受付期限」と並ぶ', (
      tester,
    ) async {
      await _openSchedule(tester);

      double top(Key key) => tester.getTopLeft(find.byKey(key)).dy;
      final tops = [
        top(ScheduleKeys.capacityValue),
        top(ScheduleKeys.bookingDaysAhead),
        top(ScheduleKeys.sameDayCutoff),
        top(ScheduleKeys.cancelDeadline),
      ];
      expect(tops, orderedEquals([...tops]..sort()));
    });

    testWidgets('設定がないときは「1か月先まで」「受け付けない」と出す', (tester) async {
      await _openSchedule(tester);

      expect(valueOf(tester, ScheduleKeys.bookingDaysAheadValue), '1か月先まで');
      expect(valueOf(tester, ScheduleKeys.sameDayCutoffValue), '受け付けない');
    });

    testWidgets('予約を受け付ける期間は 4 つの選択肢から選べ、選んで「保存する」で保存する', (tester) async {
      final storeSettings = _settingsWith(18);
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(ScheduleKeys.bookingDaysAhead);
      for (final (days, label) in [
        (14, '2週間先まで'),
        (30, '1か月先まで'),
        (60, '2か月先まで'),
        (90, '3か月先まで'),
      ]) {
        expect(
          find.descendant(
            of: find.byKey(ScheduleKeys.bookingDaysAheadOption(days)),
            matching: find.text(label),
          ),
          findsOneWidget,
        );
      }
      // 今は 90 日（_settingsWith）。
      expect(
        find.descendant(
          of: find.byKey(ScheduleKeys.bookingDaysAheadOption(90)),
          matching: find.byKey(AppOptionSheetKeys.check),
        ),
        findsOneWidget,
      );
      await app.tap(ScheduleKeys.bookingDaysAheadOption(14));
      expect(valueOf(tester, ScheduleKeys.bookingDaysAheadValue), '2週間先まで');
      expect(storeSettings.writes, isEmpty);
      await app.tap(BusinessHoursKeys.save);

      expect(storeSettings.writes, ['saveSchedule']);
      expect(
        storeSettings.bookingRules.value,
        const BookingRules(
          slotIntervalMinutes: 60,
          bookingDaysAhead: 14,
          sameDayCutoffHours: 3,
          customerCancelDeadlineHour: 18,
        ),
      );
      expect(valueOf(tester, ScheduleKeys.bookingDaysAheadValue), '2週間先まで');
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('当日予約の締切は 5 つの選択肢から選べ、「受け付けない」も選んで保存できる', (
      tester,
    ) async {
      final storeSettings = _settingsWith(24);
      final app = await _openSchedule(tester, storeSettings: storeSettings);
      expect(valueOf(tester, ScheduleKeys.sameDayCutoffValue), '開始3時間前');

      await app.tap(ScheduleKeys.sameDayCutoff);
      for (final (hours, label) in [
        (null, '受け付けない'),
        (1, '開始1時間前'),
        (2, '開始2時間前'),
        (3, '開始3時間前'),
        (6, '開始6時間前'),
      ]) {
        expect(
          find.descendant(
            of: find.byKey(ScheduleKeys.sameDayCutoffOption(hours)),
            matching: find.text(label),
          ),
          findsOneWidget,
        );
      }
      await app.tap(ScheduleKeys.sameDayCutoffOption(null));
      await app.tap(BusinessHoursKeys.save);

      expect(storeSettings.writes, ['saveSchedule']);
      expect(storeSettings.bookingRules.value.sameDayCutoffHours, isNull);
      expect(storeSettings.bookingRules.value.bookingDaysAhead, 90);
      expect(valueOf(tester, ScheduleKeys.sameDayCutoffValue), '受け付けない');
    });

    testWidgets('保存の処理中は、どの行も押せない', (tester) async {
      final storeSettings = _settingsWith(24)..writeGate = Completer<void>();
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(ScheduleKeys.sameDayCutoff);
      await app.tap(ScheduleKeys.sameDayCutoffOption(6));
      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();

      for (final row in [
        ScheduleKeys.bookingDaysAhead,
        ScheduleKeys.sameDayCutoff,
        ScheduleKeys.cancelDeadline,
      ]) {
        await tester.tap(find.byKey(row), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byKey(AppOptionSheetKeys.sheet), findsNothing);
      }

      storeSettings.writeGate!.complete();
      await tester.pumpAndSettle();

      expect(storeSettings.writes, ['saveSchedule']);
    });

    testWidgets('行は読み上げで、名前と今の値を読む', (tester) async {
      final semantics = tester.ensureSemantics();
      await _openSchedule(tester);

      for (final (key, label, value) in [
        (ScheduleKeys.bookingDaysAhead, '予約を受け付ける期間', '1か月先まで'),
        (ScheduleKeys.sameDayCutoff, '当日予約の締切', '受け付けない'),
      ]) {
        expect(
          tester.getSemantics(find.byKey(key)),
          matchesSemantics(
            label: label,
            value: value,
            isButton: true,
            hasTapAction: true,
            isEnabled: true,
            hasEnabledState: true,
          ),
        );
      }
      semantics.dispose();
    });
  });

  group('予約枠の間隔（#126、#112 要件 1・2・4・7）', () {
    bool isSelected(WidgetTester tester, int minutes) => tester
        .getSemantics(find.byKey(ScheduleKeys.slotIntervalOption(minutes)))
        .flagsCollection
        .isSelected
        .toBoolOrNull()!;

    /// 切り替えの 2 つのボタンが、どちらも押せず、選ばれていない。
    void expectDisabled(WidgetTester tester) {
      for (final minutes in BookingRules.slotIntervalMinutesOptions) {
        final flags = tester
            .getSemantics(find.byKey(ScheduleKeys.slotIntervalOption(minutes)))
            .flagsCollection;
        expect(flags.isEnabled.toBoolOrNull(), isFalse, reason: '$minutes');
        expect(flags.isSelected.toBoolOrNull(), isFalse, reason: '$minutes');
      }
    }

    testWidgets('「同時に受け付ける人数」の上に、補足と「30分」「60分」の切り替えを出し、設定がなければ 30分を選ぶ', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _openSchedule(tester);

      expect(
        find.descendant(
          of: find.byKey(ScheduleKeys.slotInterval),
          matching: find.text('予約枠の間隔'),
        ),
        findsOneWidget,
      );
      expect(find.text('時間割の1マスの長さ'), findsOneWidget);
      expect(find.text('15分'), findsNothing);
      expect(isSelected(tester, 30), isTrue);
      expect(isSelected(tester, 60), isFalse);
      expect(
        tester.getTopLeft(find.byKey(ScheduleKeys.slotInterval)).dy,
        lessThan(tester.getTopLeft(find.byKey(ScheduleKeys.capacityValue)).dy),
      );
      semantics.dispose();
    });

    testWidgets('「60分」を押すと画面の値だけが変わり、「保存する」で保存して「保存しました」を出す。ほかの設定は変えない', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final storeSettings = FakeStoreSettingsRepository(
        rules: const BookingRules(
          bookingDaysAhead: 90,
          sameDayCutoffHours: 3,
          customerCancelDeadlineHour: 18,
        ),
      );
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(ScheduleKeys.slotIntervalOption(60));
      expect(isSelected(tester, 60), isTrue);
      expect(storeSettings.writes, isEmpty);
      await app.tap(BusinessHoursKeys.save);

      expect(storeSettings.writes, ['saveSchedule']);
      expect(
        storeSettings.bookingRules.value,
        const BookingRules(
          slotIntervalMinutes: 60,
          bookingDaysAhead: 90,
          sameDayCutoffHours: 3,
          customerCancelDeadlineHour: 18,
        ),
      );
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
      expect(isSelected(tester, 60), isTrue);
      expect(isSelected(tester, 30), isFalse);
      semantics.dispose();
    });

    testWidgets('選んでいる「30分」を押しても、変更にならない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(ScheduleKeys.slotIntervalOption(30));

      expect(storeSettings.writes, isEmpty);
      expect(_saveEnabled(tester), isFalse);
    });

    testWidgets('保存の処理中は、切り替えもほかの行も押せない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository()
        ..writeGate = Completer<void>();
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(ScheduleKeys.slotIntervalOption(60));
      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();
      await tester.tap(
        find.byKey(ScheduleKeys.slotIntervalOption(30)),
        warnIfMissed: false,
      );
      await tester.tap(
        find.byKey(ScheduleKeys.cancelDeadline),
        warnIfMissed: false,
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(AppOptionSheetKeys.sheet), findsNothing);

      storeSettings.writeGate!.complete();
      await tester.pumpAndSettle();

      expect(storeSettings.writes, ['saveSchedule']);
      expect(storeSettings.bookingRules.value.slotIntervalMinutes, 60);
    });

    testWidgets('保存に失敗したら、書き込みの失敗の表示を出し、選んだ 60分を残す', (tester) async {
      final semantics = tester.ensureSemantics();
      final storeSettings = FakeStoreSettingsRepository()
        ..nextWriteError = const WriteNetworkException();
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(ScheduleKeys.slotIntervalOption(60));
      await app.tap(BusinessHoursKeys.save);

      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(isSelected(tester, 60), isTrue);
      expect(storeSettings.bookingRules.value.slotIntervalMinutes, 30);
      semantics.dispose();
    });

    testWidgets('認証の失効で書けなかったら、D-11 のダイアログを出し、ログアウトしてログイン画面に移す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository()
        ..nextWriteError = const WriteSessionExpiredException();
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(ScheduleKeys.slotIntervalOption(60));
      await app.tap(BusinessHoursKeys.save);
      await acceptSessionExpired(app);

      expect(app.auth.calls, contains('signOut'));
      expect(app.location, AppRoutes.login);
    });

    testWidgets('ボタンは 44×44 以上で押せ、読み上げでは名前・値・選択の状態を読む', (tester) async {
      final semantics = tester.ensureSemantics();
      await _openSchedule(tester);

      for (final (minutes, selected) in [(30, true), (60, false)]) {
        final option = find.byKey(ScheduleKeys.slotIntervalOption(minutes));
        final size = tester.getSize(option);
        expect(size.height, greaterThanOrEqualTo(AppSizes.tapTarget));
        expect(size.width, greaterThanOrEqualTo(AppSizes.tapTarget));
        expect(
          tester.getSemantics(option),
          matchesSemantics(
            label: '予約枠の間隔',
            value: '$minutes分',
            isButton: true,
            isSelected: selected,
            hasSelectedState: true,
            isInMutuallyExclusiveGroup: true,
            hasTapAction: true,
            isEnabled: true,
            hasEnabledState: true,
          ),
        );
      }
      semantics.dispose();
    });

    testWidgets('文字の大きさ 2.0 でも、はみ出さずに出せ、押して保存できる', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await _openSchedule(
        tester,
        storeSettings: storeSettings,
        textScale: 2,
      );

      expect(tester.takeException(), isNull);
      await tester.ensureVisible(
        find.byKey(ScheduleKeys.slotIntervalOption(60)),
      );
      await tester.pumpAndSettle();
      await app.tap(ScheduleKeys.slotIntervalOption(60));
      await app.tap(BusinessHoursKeys.save);
      expect(storeSettings.bookingRules.value.slotIntervalMinutes, 60);
    });

    testWidgets('読み込み中は、切り替えを押せない形で出し、進行表示は予約の決まりのカードの 1 か所だけ', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.bookingRules.hold = true;
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _staff),
        storeSettings: storeSettings,
        settle: false,
      );
      app.router.go(AppRoutes.staffSchedule);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(
        find.descendant(
          of: find.byKey(ScheduleKeys.slotInterval),
          matching: find.byKey(AsyncSectionKeys.loading),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(ScheduleKeys.bookingRules),
          matching: find.byKey(AsyncSectionKeys.loading),
        ),
        findsOneWidget,
      );
      expectDisabled(tester);

      storeSettings.bookingRules.release();
      await tester.pumpAndSettle();
      expect(isSelected(tester, 30), isTrue);
      semantics.dispose();
    });

    testWidgets('読み込みに失敗したら、「再試行」は予約の決まりのカードの 1 か所だけに出し、再試行で押せるようになる', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.bookingRules.error = Exception('unavailable');
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _staff),
        storeSettings: storeSettings,
      );
      await app.open(AppRoutes.staffSchedule);

      expect(find.byKey(AsyncSectionKeys.retry), findsOneWidget);
      final retry = find.descendant(
        of: find.byKey(ScheduleKeys.bookingRules),
        matching: find.byKey(AsyncSectionKeys.retry),
      );
      expect(retry, findsOneWidget);
      expectDisabled(tester);

      // 押せない切り替えを押しても、何も書かない。
      await tester.tap(
        find.byKey(ScheduleKeys.slotIntervalOption(60)),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(storeSettings.writes, isEmpty);

      storeSettings.bookingRules.error = null;
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(isSelected(tester, 30), isTrue);
      expect(
        tester
            .getSemantics(find.byKey(ScheduleKeys.slotIntervalOption(60)))
            .flagsCollection
            .isEnabled
            .toBoolOrNull(),
        isTrue,
      );
      semantics.dispose();
    });
  });
}
