import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_section.dart';
import 'package:reservation_app/features/store_settings/presentation/closed_days_section.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_page.dart';
import 'package:reservation_app/features/store_settings/presentation/settings_impact_dialog.dart';
import 'package:reservation_app/features/store_settings/presentation/unsaved_changes_dialog.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';

// 営業時間・予約枠の画面（/staff/schedule、#98）。曜日ごとの営業時間の欄は
// business_hours_section_test.dart、臨時休業の欄は closed_days_section_test.dart。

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
  return app;
}

void main() {
  group('表示', () {
    testWidgets('上部バーに「営業時間・予約枠」と「管理者」の印を出す', (
      tester,
    ) async {
      await _openSchedule(tester);

      final bar = find.byType(AppTopBar);
      expect(
        find.descendant(of: bar, matching: find.text('営業時間・予約枠')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: bar, matching: find.text('管理者')),
        findsOneWidget,
      );
    });

    testWidgets('上から「曜日ごとの営業時間」「予約枠の設定」「臨時休業」の欄が並ぶ', (tester) async {
      await _openSchedule(tester);

      final headings = ['曜日ごとの営業時間', '予約枠の設定', '臨時休業'];
      final tops = <double>[];
      for (final heading in headings) {
        await tester.ensureVisible(find.text(heading));
        await tester.pumpAndSettle();
        tops.add(
          tester.getTopLeft(find.text(heading)).dy +
              tester
                  .state<ScrollableState>(find.byType(Scrollable).first)
                  .position
                  .pixels,
        );
      }
      expect(tops, orderedEquals([...tops]..sort()));
      await tester.ensureVisible(find.byKey(ClosedDaysKeys.add));
      expect(find.byKey(BusinessHoursKeys.save), findsOneWidget);
    });

    testWidgets('後続の Spec で足すもの（受付停止）は出さない', (
      tester,
    ) async {
      await _openSchedule(tester);

      for (final text in ['臨時休業・受付停止', '休業日・停止時間を追加']) {
        expect(find.text(text), findsNothing, reason: text);
      }
    });

    testWidgets('戻るを押すと、管理者のホームに戻る（デザイン案の戻るの行き先）', (tester) async {
      final app = await _openSchedule(tester);

      await app.tap(AppTopBarKeys.back);

      expect(app.location, AppRoutes.staffHome);
    });

    testWidgets('文字の大きさ 2.0 でも、はみ出さずに出せる', (tester) async {
      await _openSchedule(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {const JstDate(2026, 11, 25)},
        ),
        textScale: 2,
      );

      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(ScheduleKeys.capacityIncrease));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(ClosedDaysKeys.add));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('同時に受け付ける人数（準備中、#87 の L3）', () {
    testWidgets('「1名」と −・＋ のボタンを出す', (tester) async {
      await _openSchedule(tester);

      expect(find.text('同時に受け付ける人数'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(ScheduleKeys.capacityValue)).data,
        '1名',
      );
      expect(find.byTooltip('減らす'), findsOneWidget);
      expect(find.byTooltip('増やす'), findsOneWidget);
    });

    testWidgets('−・＋ は「減らす」「増やす」と読み上げ、読み上げからも押せる', (tester) async {
      final semantics = tester.ensureSemantics();
      await _openSchedule(tester);

      for (final (key, label) in [
        (ScheduleKeys.capacityDecrease, '減らす'),
        (ScheduleKeys.capacityIncrease, '増やす'),
      ]) {
        await tester.ensureVisible(find.byKey(key));
        expect(
          tester.getSemantics(
            find.descendant(
              of: find.byKey(key),
              matching: find.byType(OutlinedButton),
            ),
          ),
          isSemantics(label: label, isButton: true, hasTapAction: true),
          reason: label,
        );
      }
      semantics.dispose();
    });

    for (final (name, key) in [
      ('＋', ScheduleKeys.capacityIncrease),
      ('−', ScheduleKeys.capacityDecrease),
    ]) {
      testWidgets('$name を押すと「準備中です」を出し、人数は 1 名のままで、何も保存しない', (
        tester,
      ) async {
        final storeSettings = FakeStoreSettingsRepository();
        final app = await _openSchedule(tester, storeSettings: storeSettings);

        await app.tap(key);

        expect(
          tester.widget<Text>(find.byKey(ScheduleKeys.comingSoon)).data,
          '準備中です',
        );
        // 失敗ではなく、お知らせの通知（ink の地とベル）にする。
        expect(
          tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
          AppColors.ink,
        );
        expect(
          tester.widget<AppToastContent>(find.byType(AppToastContent)).kind,
          AppToastKind.info,
        );
        expect(
          tester.widget<Text>(find.byKey(ScheduleKeys.capacityValue)).data,
          '1名',
        );
        expect(storeSettings.writes, isEmpty);
        expect(app.location, AppRoutes.staffSchedule);
      });
    }
  });

  group('「保存する」（#281 要件 1〜3・14・15）', () {
    const nov25 = JstDate(2026, 11, 25);
    const nov20 = JstDate(2026, 11, 20);

    bool saveEnabled(WidgetTester tester) =>
        tester
            .widget<ButtonStyleButton>(find.byKey(BusinessHoursKeys.save))
            .onPressed !=
        null;

    /// 予約枠の間隔のボタンと予約の決まりの行（読み上げで押せるかを出す）を押せるか。
    bool enabled(WidgetTester tester, Key key) => tester
        .getSemantics(find.byKey(key))
        .flagsCollection
        .isEnabled
        .toBoolOrNull()!;

    /// 編集の操作がすべて押せるか・すべて押せないかを確かめる。
    void expectEditable(WidgetTester tester, {required bool editable}) {
      expect(
        tester
                .widget<Switch>(
                  find.byKey(BusinessHoursKeys.openSwitch(DateTime.monday)),
                )
                .onChanged !=
            null,
        editable,
      );
      for (final key in [
        ScheduleKeys.slotIntervalOption(60),
        ScheduleKeys.bookingDaysAhead,
        ScheduleKeys.sameDayCutoff,
        ScheduleKeys.cancelDeadline,
      ]) {
        expect(enabled(tester, key), editable, reason: '$key');
      }
      expect(
        tester
                .widget<AppOutlinedButton>(find.byKey(ClosedDaysKeys.add))
                .onPressed !=
            null,
        editable,
      );
      expect(
        tester
                .widget<IconButton>(find.byKey(ClosedDaysKeys.remove(nov25)))
                .onPressed !=
            null,
        editable,
      );
    }

    testWidgets('営業時間・予約の決まり・休業日を変えても保存せず、「保存する」で 1 回でまとめて保存する', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {nov25});
      final app = await _openSchedule(tester, storeSettings: storeSettings);
      expect(saveEnabled(tester), isFalse);

      await app.tap(BusinessHoursKeys.openSwitch(DateTime.monday));
      await tester.ensureVisible(
        find.byKey(ScheduleKeys.slotIntervalOption(60)),
      );
      await app.tap(ScheduleKeys.slotIntervalOption(60));
      // 11/20 を足し、11/25 を外す。
      await app.tap(ClosedDaysKeys.add);
      await tester.tap(
        find.descendant(
          of: find.byType(DatePickerDialog),
          matching: find.text('20'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await app.tap(ClosedDaysKeys.remove(nov25));
      expect(find.byKey(ClosedDaysKeys.row(nov20)), findsOneWidget);
      expect(find.byKey(ClosedDaysKeys.row(nov25)), findsNothing);
      expect(storeSettings.writes, isEmpty);
      expect(saveEnabled(tester), isTrue);

      await app.tap(BusinessHoursKeys.save);

      expect(storeSettings.writes, ['saveSchedule']);
      expect(
        storeSettings.businessHours.value,
        seedBusinessHours.withDay(
          DateTime.monday,
          const DayHours(
            isOpen: true,
            openTime: JstTime(10, 0),
            closeTime: JstTime(19, 0),
          ),
        ),
      );
      expect(
        storeSettings.bookingRules.value,
        BookingRules.defaults.copyWith(slotIntervalMinutes: 60),
      );
      expect(storeSettings.closed.value, {nov20});
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('処理中は、編集の操作をすべて押せず、進行表示は「保存する」にだけ出る', (tester) async {
      final semantics = tester.ensureSemantics();
      final storeSettings = FakeStoreSettingsRepository(
        closedDates: {nov25},
      )..writeGate = Completer<void>();
      final app = await _openSchedule(tester, storeSettings: storeSettings);
      await app.tap(BusinessHoursKeys.openSwitch(DateTime.monday));

      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();

      expect(find.byKey(BusinessHoursKeys.saving), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expectEditable(tester, editable: false);

      storeSettings.writeGate!.complete();
      await tester.pumpAndSettle();
      expectEditable(tester, editable: true);
      semantics.dispose();
    });

    testWidgets('休業日の読み込みに失敗している間は、変更があっても押せない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.closed.error = Exception('unavailable');
      final app = await _openSchedule(tester, storeSettings: storeSettings);

      await app.tap(BusinessHoursKeys.openSwitch(DateTime.monday));

      expect(find.byKey(BusinessHoursKeys.save), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
    });
  });

  group('保存せずに離れるとき（A-07、#281 要件 16〜18）', () {
    const nov13 = JstDate(2026, 11, 13); // 金曜

    Finder a07() => find.byKey(UnsavedChangesDialog.dialogKey);

    bool a07SaveEnabled(WidgetTester tester) =>
        tester
            .widget<ButtonStyleButton>(
              find.descendant(
                of: find.byKey(UnsavedChangesDialog.saveKey),
                matching: find.byWidgetPredicate(
                  (widget) => widget is ButtonStyleButton,
                ),
              ),
            )
            .onPressed !=
        null;

    bool mondayOpen(WidgetTester tester) => tester
        .widget<Switch>(
          find.byKey(BusinessHoursKeys.openSwitch(DateTime.monday)),
        )
        .value;

    /// 開いて、月曜の営業する／定休日を切り替える（変えた項目を 1 つ作る）。
    Future<AppHarness> openAndEdit(
      WidgetTester tester, {
      FakeStoreSettingsRepository? storeSettings,
      FakeReservationRepository? reservations,
      double textScale = 1,
    }) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _staff),
        storeSettings: storeSettings,
        reservations: reservations,
        textScale: textScale,
      );
      await app.open(AppRoutes.staffSchedule);
      await app.tap(BusinessHoursKeys.openSwitch(DateTime.monday));
      return app;
    }

    Future<void> deviceBack(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    testWidgets('変えていなければ、上部のバーの戻る・端末の戻る・下のタブで、A-07 を出さずに離れる', (
      tester,
    ) async {
      final app = await _openSchedule(tester);
      await app.tap(AppTopBarKeys.back);
      expect(a07(), findsNothing);
      expect(app.location, AppRoutes.staffHome);

      await app.open(AppRoutes.staffSchedule);
      await app.tap(AppTabKeys.staffMenus);
      expect(a07(), findsNothing);
      expect(app.location, AppRoutes.staffMenus);

      // 端末の戻るは、変えていなければ今と同じ動きのまま（#281 要件 16）。この画面は
      // 下のタブの最初の画面で戻る先がないので、アプリの中では移らず、端末に任せる
      // （ほかのタブの最初の画面と同じ）。
      await app.open(AppRoutes.staffSchedule);
      expect(app.router.canPop(), isFalse);
      await deviceBack(tester);
      expect(a07(), findsNothing);
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('変えたあと、上部のバーの戻るで A-07 を出す。文言とボタンはデザイン案のとおり', (
      tester,
    ) async {
      final app = await openAndEdit(tester);

      await app.tap(AppTopBarKeys.back);

      expect(a07(), findsOneWidget);
      expect(find.text('変更が保存されていません'), findsOneWidget);
      expect(find.text('保存してから移動しますか？'), findsOneWidget);
      for (final (key, label) in [
        (UnsavedChangesDialog.saveKey, '保存する'),
        (UnsavedChangesDialog.discardKey, '保存せずに移動'),
        (UnsavedChangesDialog.cancelKey, 'キャンセル'),
      ]) {
        expect(
          find.descendant(of: find.byKey(key), matching: find.text(label)),
          findsOneWidget,
        );
      }
      // 上から「保存する」「保存せずに移動」「キャンセル」。
      final tops = [
        for (final key in [
          UnsavedChangesDialog.saveKey,
          UnsavedChangesDialog.discardKey,
          UnsavedChangesDialog.cancelKey,
        ])
          tester.getTopLeft(find.byKey(key)).dy,
      ];
      expect(tops, orderedEquals([...tops]..sort()));
      expect(a07SaveEnabled(tester), isTrue);
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('「キャンセル」・外を押す・端末の戻るでは、離れず、編集が残る', (tester) async {
      final app = await openAndEdit(tester);
      final edited = mondayOpen(tester);

      await app.tap(AppTopBarKeys.back);
      await app.tap(UnsavedChangesDialog.cancelKey);
      expect(a07(), findsNothing);
      expect(app.location, AppRoutes.staffSchedule);

      await app.tap(AppTopBarKeys.back);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(a07(), findsNothing);
      expect(app.location, AppRoutes.staffSchedule);

      await app.tap(AppTabKeys.staffHome);
      await deviceBack(tester);
      expect(a07(), findsNothing);
      expect(app.location, AppRoutes.staffSchedule);
      expect(mondayOpen(tester), edited);
    });

    testWidgets('「保存せずに移動」で、保存せずに押した操作の行き先に移る（上部のバーの戻る）', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await openAndEdit(tester, storeSettings: storeSettings);

      await app.tap(AppTopBarKeys.back);
      await app.tap(UnsavedChangesDialog.discardKey);

      expect(app.location, AppRoutes.staffHome);
      expect(storeSettings.writes, isEmpty);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsNothing);
    });

    testWidgets('端末の戻るで A-07 を出し、「保存せずに移動」で管理者のホームに移る', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await openAndEdit(tester, storeSettings: storeSettings);

      await deviceBack(tester);
      expect(a07(), findsOneWidget);
      await app.tap(UnsavedChangesDialog.discardKey);

      expect(app.location, AppRoutes.staffHome);
      expect(storeSettings.writes, isEmpty);
    });

    for (final (name, tab, location) in [
      ('ホーム', AppTabKeys.staffHome, AppRoutes.staffHome),
      ('予約', AppTabKeys.staffReservations, AppRoutes.staffReservations),
      ('メニュー', AppTabKeys.staffMenus, AppRoutes.staffMenus),
    ]) {
      testWidgets('下のタブの「$name」で A-07 を出し、「保存せずに移動」でそのタブに移る', (
        tester,
      ) async {
        final storeSettings = FakeStoreSettingsRepository();
        final app = await openAndEdit(tester, storeSettings: storeSettings);

        await app.tap(tab);
        expect(a07(), findsOneWidget);
        expect(app.location, AppRoutes.staffSchedule);
        await app.tap(UnsavedChangesDialog.discardKey);

        expect(app.location, location);
        expect(storeSettings.writes, isEmpty);
      });
    }

    testWidgets('今選ばれている「店舗」のタブを押しても、A-07 を出さず、編集が残る', (tester) async {
      final app = await openAndEdit(tester);
      final edited = mondayOpen(tester);

      await app.tap(AppTabKeys.staffSchedule);

      expect(a07(), findsNothing);
      expect(app.location, AppRoutes.staffSchedule);
      expect(mondayOpen(tester), edited);
    });

    testWidgets('「保存する」で保存してから下のタブの行き先に移り、移った先に「保存しました」を出す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await openAndEdit(tester, storeSettings: storeSettings);

      await app.tap(AppTabKeys.staffMenus);
      await app.tap(UnsavedChangesDialog.saveKey);

      expect(storeSettings.writes, ['saveSchedule']);
      expect(
        storeSettings.businessHours.value.byWeekday[DateTime.monday]?.isOpen,
        isTrue,
      );
      expect(app.location, AppRoutes.staffMenus);
      expect(
        find.descendant(
          of: find.byKey(WriteFeedbackKeys.succeeded),
          matching: find.text('保存しました'),
          matchRoot: true,
        ),
        findsOneWidget,
      );
    });

    testWidgets('「保存する」で保存してから、上部のバーの戻るの行き先（管理者のホーム）に移る', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await openAndEdit(tester, storeSettings: storeSettings);

      await app.tap(AppTopBarKeys.back);
      await app.tap(UnsavedChangesDialog.saveKey);

      expect(storeSettings.writes, ['saveSchedule']);
      expect(app.location, AppRoutes.staffHome);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('端末の戻るの A-07 で「保存する」なら、保存してから管理者のホームに移る', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await openAndEdit(tester, storeSettings: storeSettings);

      await deviceBack(tester);
      await app.tap(UnsavedChangesDialog.saveKey);

      expect(storeSettings.writes, ['saveSchedule']);
      expect(app.location, AppRoutes.staffHome);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('「保存する」で予約にかかるときは確認を出し、「戻る」なら保存せずにとどまる', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: [
          Reservation(
            id: 'fri-10',
            menuName: '全身整体',
            durationMinutes: 60,
            priceYen: 6000,
            startAt: nov13.at(const JstTime(10, 0)),
            status: ReservationStatus.booked,
          ),
        ],
      );
      final app = await openAndEdit(
        tester,
        storeSettings: storeSettings,
        reservations: reservations,
      );
      // 金曜も定休日にする（予約にかかる）。
      await app.tap(BusinessHoursKeys.openSwitch(DateTime.friday));

      await app.tap(AppTabKeys.staffHome);
      await app.tap(UnsavedChangesDialog.saveKey);
      expect(find.byType(SettingsImpactDialog), findsOneWidget);
      await app.tap(SettingsImpactDialog.backKey);

      expect(storeSettings.writes, isEmpty);
      expect(app.location, AppRoutes.staffSchedule);
      expect(
        tester
            .widget<Switch>(
              find.byKey(BusinessHoursKeys.openSwitch(DateTime.friday)),
            )
            .value,
        isFalse,
      );

      // 確認で「このまま保存する」なら、保存してから移る。
      await app.tap(AppTabKeys.staffHome);
      await app.tap(UnsavedChangesDialog.saveKey);
      await app.tap(SettingsImpactDialog.saveKey);
      expect(storeSettings.writes, ['saveSchedule']);
      expect(app.location, AppRoutes.staffHome);
    });

    testWidgets('「保存する」で失敗したら、移らずにとどまり、失敗を知らせて編集を残す', (tester) async {
      final storeSettings = FakeStoreSettingsRepository()
        ..nextWriteError = WriteNetworkException(Exception('offline'));
      final app = await openAndEdit(tester, storeSettings: storeSettings);
      final edited = mondayOpen(tester);

      await app.tap(AppTabKeys.staffHome);
      await app.tap(UnsavedChangesDialog.saveKey);

      expect(app.location, AppRoutes.staffSchedule);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(mondayOpen(tester), edited);
    });

    testWidgets('営業時間の形が合わないときも A-07 を出し、「保存する」だけ押せない', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(
        hours: seedBusinessHours.withDay(
          DateTime.saturday,
          const DayHours(
            isOpen: true,
            openTime: JstTime(18, 0),
            closeTime: JstTime(10, 0),
          ),
        ),
      );
      final app = await openAndEdit(tester, storeSettings: storeSettings);

      await app.tap(AppTabKeys.staffHome);

      expect(a07(), findsOneWidget);
      expect(a07SaveEnabled(tester), isFalse);
      await app.tap(UnsavedChangesDialog.discardKey);
      expect(app.location, AppRoutes.staffHome);
      expect(storeSettings.writes, isEmpty);
    });

    testWidgets('休業日を読めていないときも A-07 を出し、「保存する」だけ押せない', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.closed.error = Exception('unavailable');
      final app = await openAndEdit(tester, storeSettings: storeSettings);

      await app.tap(AppTopBarKeys.back);

      expect(a07(), findsOneWidget);
      expect(a07SaveEnabled(tester), isFalse);
      await app.tap(UnsavedChangesDialog.cancelKey);
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('保存の処理中は、下のタブ・上部のバーの戻る・端末の戻るで離れず、A-07 も出さない', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository()
        ..writeGate = Completer<void>();
      final app = await openAndEdit(tester, storeSettings: storeSettings);
      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();
      expect(find.byKey(BusinessHoursKeys.saving), findsOneWidget);

      await tester.tap(find.byKey(AppTabKeys.staffHome));
      await tester.pump();
      await tester.tap(find.byKey(AppTopBarKeys.back));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();

      expect(a07(), findsNothing);
      expect(app.location, AppRoutes.staffSchedule);

      storeSettings.writeGate!.complete();
      await tester.pumpAndSettle();
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('閉じている途中（ブラウザの戻るなど）に下のタブを押しても、閉じる画面の A-07 は出さずに移る', (
      tester,
    ) async {
      final app = await openAndEdit(tester);

      // Web のブラウザの戻る・URL の入力と同じく、確かめずに離れる（要件 18）。
      app.router.go(AppRoutes.staffReservations);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(AppTabKeys.staffMenus));
      await tester.pumpAndSettle();

      expect(a07(), findsNothing);
      expect(app.location, AppRoutes.staffMenus);
    });

    testWidgets('閉じている途中なら、保存の処理中でも、下のタブで移れる', (tester) async {
      final storeSettings = FakeStoreSettingsRepository()
        ..writeGate = Completer<void>();
      final app = await openAndEdit(tester, storeSettings: storeSettings);
      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();

      app.router.go(AppRoutes.staffReservations);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(AppTabKeys.staffMenus));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(a07(), findsNothing);
      expect(app.location, AppRoutes.staffMenus);
      storeSettings.writeGate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('端末の戻るを続けて押しても、A-07 は 1 枚だけ出る', (tester) async {
      final app = await openAndEdit(tester);

      // A-07 が出る前に、2 回目を押す。
      unawaited(tester.binding.handlePopRoute());
      unawaited(tester.binding.handlePopRoute());
      await tester.pumpAndSettle();

      expect(a07(), findsOneWidget);
      await app.tap(UnsavedChangesDialog.discardKey);
      expect(a07(), findsNothing);
      expect(app.location, AppRoutes.staffHome);
    });

    testWidgets(
      'A-07 を出している間も、この画面は下のタブの中の今の画面として確かめる（端末の戻るで A-07 を閉じたあと、もう一度出せる）',
      (
        tester,
      ) async {
        final app = await openAndEdit(tester);

        await app.tap(AppTabKeys.staffHome);
        await deviceBack(tester);
        await app.tap(AppTabKeys.staffHome);

        expect(a07(), findsOneWidget);
        expect(app.location, AppRoutes.staffSchedule);
      },
    );

    testWidgets('文字の大きさ 2.0 でも、A-07 がはみ出さず、ボタンは 44×44 以上', (
      tester,
    ) async {
      final app = await openAndEdit(tester, textScale: 2);

      await app.tap(AppTopBarKeys.back);

      expect(tester.takeException(), isNull);
      for (final key in [
        UnsavedChangesDialog.saveKey,
        UnsavedChangesDialog.discardKey,
        UnsavedChangesDialog.cancelKey,
      ]) {
        await tester.ensureVisible(find.byKey(key));
        await tester.pumpAndSettle();
        final size = tester.getSize(find.byKey(key));
        expect(size.width, greaterThanOrEqualTo(44), reason: '$key');
        expect(size.height, greaterThanOrEqualTo(44), reason: '$key');
      }
      expect(tester.takeException(), isNull);
    });
  });
}
