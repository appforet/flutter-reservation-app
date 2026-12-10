import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_section.dart';
import 'package:reservation_app/features/store_settings/presentation/closed_days_section.dart';
import 'package:reservation_app/features/store_settings/presentation/settings_impact_dialog.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';

// 設定の変更が予約済みの予約にかかるときの確認（要件 52・53）。
// 既定の今は、日本時間 2026-11-12（木）9:00。

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

const int _friday = DateTime.friday;
const _nov13 = JstDate(2026, 11, 13); // 金曜
const _nov14 = JstDate(2026, 11, 14); // 土曜

Reservation _reservation(
  String id,
  JstDate date,
  JstTime start, {
  ReservationStatus status = ReservationStatus.booked,
}) => Reservation(
  id: id,
  menuName: '全身整体',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: date.at(start),
  status: status,
);

/// 金曜（11/13）に予約済みが 2 件・キャンセル済みが 1 件、土曜（11/14）に予約済みが 1 件。
List<Reservation> _reservations() => [
  _reservation('fri-10', _nov13, const JstTime(10, 0)),
  _reservation('fri-15', _nov13, const JstTime(15, 0)),
  _reservation(
    'fri-12-cancelled',
    _nov13,
    const JstTime(12, 0),
    status: ReservationStatus.cancelled,
  ),
  _reservation('sat-10', _nov14, const JstTime(10, 0)),
];

const _message = 'この変更の対象に予約が 2 件あります';

Future<AppHarness> _open(
  WidgetTester tester,
  String route, {
  required FakeStoreSettingsRepository storeSettings,
  required FakeReservationRepository reservations,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _staff),
    storeSettings: storeSettings,
    reservations: reservations,
  );
  app.router.go(route);
  await tester.pumpAndSettle();
  return app;
}

Finder _textIn(Key key, String text) => find.descendant(
  of: find.byKey(key),
  matching: find.text(text),
  matchRoot: true,
);

bool _switchValue(WidgetTester tester, int weekday) => tester
    .widget<Switch>(find.byKey(BusinessHoursKeys.openSwitch(weekday)))
    .value;

/// 臨時休業の欄で「休業日を追加」を押し、[day] 日を選んで「OK」を押す。
Future<void> _addClosedDay(WidgetTester tester, int day) async {
  await tester.ensureVisible(find.byKey(ClosedDaysKeys.add));
  await tester.tap(find.byKey(ClosedDaysKeys.add));
  await tester.pumpAndSettle();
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
  group('確認のダイアログ', () {
    testWidgets('A-04 の形: 題名は件数入り、本文は個別の連絡の案内、ボタンは上から「このまま保存する」（danger）「戻る」', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: SettingsImpactDialog(count: 3)),
        ),
      );

      final dialog = tester.widget<AppDialog>(find.byType(AppDialog));
      expect(dialog.tone, AppDialogTone.danger);
      expect(dialog.icon, AppIconGlyph.calendar);
      expect(dialog.details, isEmpty);
      expect(find.text('この変更の対象に予約が 3 件あります'), findsOneWidget);
      expect(
        find.text('予約は自動ではキャンセルされません。お客様に個別にご連絡のうえ、必要ならキャンセルしてください。'),
        findsOneWidget,
      );
      expect(
        _textIn(SettingsImpactDialog.saveKey, 'このまま保存する'),
        findsOneWidget,
      );
      expect(_textIn(SettingsImpactDialog.backKey, '戻る'), findsOneWidget);
      // 上が「このまま保存する」、下が「戻る」。
      expect(
        tester.getCenter(find.byKey(SettingsImpactDialog.saveKey)).dy,
        lessThan(tester.getCenter(find.byKey(SettingsImpactDialog.backKey)).dy),
      );
      // デザイン案の予約の一覧と「予約を確認する」は置かない。
      expect(find.text('予約を確認する'), findsNothing);
    });
  });

  group('営業時間の保存（「保存する」）', () {
    testWidgets('対象の予約があるときは、保存の前に件数入りの確認を出し、まだ保存しない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      // 金曜を定休日にする。
      await app.tap(BusinessHoursKeys.openSwitch(_friday));
      await app.tap(BusinessHoursKeys.save);

      expect(find.byType(SettingsImpactDialog), findsOneWidget);
      expect(find.text(_message), findsOneWidget);
      expect(storeSettings.writes, isEmpty);
    });

    testWidgets('「保存する」で保存され、予約は変わらない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await app.tap(BusinessHoursKeys.openSwitch(_friday));
      await app.tap(BusinessHoursKeys.save);
      await app.tap(SettingsImpactDialog.saveKey);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(storeSettings.writes, ['saveSchedule']);
      expect(
        storeSettings.businessHours.value.byWeekday[_friday]?.isOpen,
        isFalse,
      );
      expect(_textIn(WriteFeedbackKeys.succeeded, '保存しました'), findsOneWidget);
      expect(reservations.reservations, _reservations());
      expect(reservations.createCalls, 0);
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('「戻る」で保存されず、入力した内容が残っている', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await app.tap(BusinessHoursKeys.openSwitch(_friday));
      await app.tap(BusinessHoursKeys.save);
      await app.tap(SettingsImpactDialog.backKey);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(storeSettings.writes, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      expect(app.location, AppRoutes.staffSchedule);
      // 金曜を定休日にした入力が残っていて、もう一度保存できる。
      expect(_switchValue(tester, _friday), isFalse);
      expect(
        _textIn(BusinessHoursKeys.regularHoliday(_friday), '定休日'),
        findsOneWidget,
      );

      await app.tap(BusinessHoursKeys.save);
      expect(find.text(_message), findsOneWidget);
    });

    testWidgets('対象の予約が 0 件のときは、確認を出さずに保存する', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      // 月曜（定休日）を営業にする。予約のある日にはかからない。
      await app.tap(BusinessHoursKeys.openSwitch(DateTime.monday));
      await app.tap(BusinessHoursKeys.save);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(reservations.fetchBookedCalls, 1);
      expect(storeSettings.writes, ['saveSchedule']);
      expect(_textIn(WriteFeedbackKeys.succeeded, '保存しました'), findsOneWidget);
    });

    testWidgets('件数を数える間は、ボタンを押せず進行表示が出る', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository()
        ..fetchBookedGate = Completer<void>();
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );
      await app.tap(BusinessHoursKeys.openSwitch(DateTime.monday));

      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();

      expect(find.byKey(BusinessHoursKeys.saving), findsOneWidget);
      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();
      expect(reservations.fetchBookedCalls, 1);

      reservations.fetchBookedGate!.complete();
      await tester.pumpAndSettle();
      expect(storeSettings.writes, ['saveSchedule']);
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('件数の数え上げが失敗したら、保存せず書き込みの失敗の表示を出し、入力を残す', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      )..nextFetchBookedError = const WriteNetworkException();
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await app.tap(BusinessHoursKeys.openSwitch(_friday));
      await app.tap(BusinessHoursKeys.save);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(storeSettings.writes, isEmpty);
      expect(
        _textIn(
          WriteFeedbackKeys.failed,
          '保存できませんでした。通信状況を確認して、もう一度お試しください',
        ),
        findsOneWidget,
      );
      expect(app.location, AppRoutes.staffSchedule);
      expect(_switchValue(tester, _friday), isFalse);
      expect(app.logger.errors, isNotEmpty);
    });
  });

  group('休業日の追加（#281 要件 11・13）', () {
    testWidgets('足しただけでは数えず確認も出さない。「保存する」で件数入りの確認を出し、まだ保存しない', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await _addClosedDay(tester, 13);
      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(reservations.fetchBookedCalls, 0);

      await app.tap(BusinessHoursKeys.save);

      expect(find.text(_message), findsOneWidget);
      expect(storeSettings.writes, isEmpty);
    });

    testWidgets('確認の「このまま保存する」で保存され、予約は変わらない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await _addClosedDay(tester, 13);
      await app.tap(BusinessHoursKeys.save);
      await app.tap(SettingsImpactDialog.saveKey);

      expect(storeSettings.writes, ['saveSchedule']);
      expect(storeSettings.closed.value, {_nov13});
      expect(find.byKey(ClosedDaysKeys.row(_nov13)), findsOneWidget);
      expect(_textIn(WriteFeedbackKeys.succeeded, '保存しました'), findsOneWidget);
      expect(reservations.reservations, _reservations());
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('「戻る」で保存されず、足した日は一覧に残り、また「保存する」を押せる', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await _addClosedDay(tester, 13);
      await app.tap(BusinessHoursKeys.save);
      await app.tap(SettingsImpactDialog.backKey);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(storeSettings.writes, isEmpty);
      expect(find.byKey(ClosedDaysKeys.row(_nov13)), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(app.location, AppRoutes.staffSchedule);
      expect(
        tester
            .widget<ButtonStyleButton>(find.byKey(BusinessHoursKeys.save))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('対象の予約が 0 件のときは、確認を出さずに保存する', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await _addClosedDay(tester, 25);
      await app.tap(BusinessHoursKeys.save);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(storeSettings.writes, ['saveSchedule']);
      expect(storeSettings.closed.value, {const JstDate(2026, 11, 25)});
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('件数の数え上げが失敗したら、保存せず書き込みの失敗の表示を出し、足した日を残す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      )..nextFetchBookedError = const WriteNetworkException();
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await _addClosedDay(tester, 13);
      await app.tap(BusinessHoursKeys.save);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(storeSettings.writes, isEmpty);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(find.byKey(ClosedDaysKeys.row(_nov13)), findsOneWidget);
      expect(app.location, AppRoutes.staffSchedule);
    });

    testWidgets('休業日を外すだけなら、予約を数えず確認も出さない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov13});
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await app.tap(ClosedDaysKeys.remove(_nov13));
      await app.tap(BusinessHoursKeys.save);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(reservations.fetchBookedCalls, 0);
      expect(storeSettings.writes, ['saveSchedule']);
      expect(storeSettings.closed.value, isEmpty);
    });

    testWidgets('営業時間の変更と休業日の追加を一緒に保存すると、件数を 1 回のダイアログにまとめる', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      // 金曜を定休日にし（金曜の 2 件）、金曜の 11/13（同じ 2 件）と土曜の 11/14
      // （1 件）を休業日に足す。
      await app.tap(BusinessHoursKeys.openSwitch(_friday));
      await _addClosedDay(tester, 13);
      await _addClosedDay(tester, 14);
      expect(find.byType(SettingsImpactDialog), findsNothing);
      await app.tap(BusinessHoursKeys.save);

      expect(find.byType(SettingsImpactDialog), findsOneWidget);
      expect(find.text('この変更の対象に予約が 3 件あります'), findsOneWidget);
      await app.tap(SettingsImpactDialog.saveKey);

      // 確認は 1 回だけで、保存まで進む。
      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(reservations.fetchBookedCalls, 1);
      expect(storeSettings.writes, ['saveSchedule']);
      expect(
        storeSettings.businessHours.value.byWeekday[_friday]?.isOpen,
        isFalse,
      );
      expect(storeSettings.closed.value, {_nov13, _nov14});
      expect(_textIn(WriteFeedbackKeys.succeeded, '保存しました'), findsOneWidget);
    });
  });

  group('確認のあとの書き込みの失敗', () {
    testWidgets('営業時間: 「保存する」のあと書き込みに失敗しても、もう一度保存できる', (tester) async {
      final storeSettings = FakeStoreSettingsRepository()
        ..nextWriteError = const WriteNetworkException();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await app.tap(BusinessHoursKeys.openSwitch(_friday));
      await app.tap(BusinessHoursKeys.save);
      await app.tap(SettingsImpactDialog.saveKey);

      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(storeSettings.writes, ['saveSchedule']);
      expect(_switchValue(tester, _friday), isFalse);

      // 失敗の表示が出ている間に、もう一度保存すると、確認が出て、保存できる（#53）。
      await app.tap(BusinessHoursKeys.save);
      expect(find.text(_message), findsOneWidget);
      await app.tap(SettingsImpactDialog.saveKey);

      expect(storeSettings.writes, ['saveSchedule', 'saveSchedule']);
      expect(
        storeSettings.businessHours.value.byWeekday[_friday]?.isOpen,
        isFalse,
      );
      expect(_textIn(WriteFeedbackKeys.succeeded, '保存しました'), findsOneWidget);
    });

    testWidgets('休業日: 「保存する」のあと書き込みに失敗しても、足した日は残り、もう一度保存できる', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository()
        ..nextWriteError = const WriteNetworkException();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await _addClosedDay(tester, 13);
      await app.tap(BusinessHoursKeys.save);
      await app.tap(SettingsImpactDialog.saveKey);

      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(find.byKey(ClosedDaysKeys.row(_nov13)), findsOneWidget);
      expect(storeSettings.closed.value, isEmpty);

      await app.tap(BusinessHoursKeys.save);
      expect(find.text(_message), findsOneWidget);
      await app.tap(SettingsImpactDialog.saveKey);

      expect(find.byKey(ClosedDaysKeys.row(_nov13)), findsOneWidget);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
      expect(storeSettings.writes, ['saveSchedule', 'saveSchedule']);
      expect(storeSettings.closed.value, {_nov13});
    });
  });

  group('休業日を足したあとの処理中', () {
    testWidgets('件数を数える間は、追加と削除のボタンを押せず、進行表示は「保存する」に出る。二度押しでも 1 回だけ数える', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov14});
      final reservations = FakeReservationRepository()
        ..fetchBookedGate = Completer<void>();
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await _addClosedDay(tester, 25);
      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byKey(BusinessHoursKeys.saving), findsOneWidget);
      expect(
        tester
            .widget<AppOutlinedButton>(find.byKey(ClosedDaysKeys.add))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(ClosedDaysKeys.remove(_nov14)))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();
      expect(reservations.fetchBookedCalls, 1);

      reservations.fetchBookedGate!.complete();
      await tester.pumpAndSettle();
      expect(storeSettings.writes, ['saveSchedule']);
      expect(find.byKey(BusinessHoursKeys.saving), findsNothing);
      expect(app.location, AppRoutes.staffSchedule);
    });
  });

  group('新しくかかる予約だけを数える', () {
    testWidgets('休業日の日の予約は、その曜日を定休日にしても数えず、確認を出さない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov13});
      final reservations = FakeReservationRepository(
        reservations: [
          _reservation('fri-10', _nov13, const JstTime(10, 0)),
        ],
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await app.tap(BusinessHoursKeys.openSwitch(_friday));
      await app.tap(BusinessHoursKeys.save);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(storeSettings.writes, ['saveSchedule']);
    });

    testWidgets('定休日の曜日の予約は、その日を休業日にしても数えず、確認を出さない', (tester) async {
      // 2026-11-16 は月曜（初期データでは定休日）。
      const nov16 = JstDate(2026, 11, 16);
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: [_reservation('mon-10', nov16, const JstTime(10, 0))],
      );
      final app = await _open(
        tester,
        AppRoutes.staffSchedule,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await _addClosedDay(tester, 16);
      await app.tap(BusinessHoursKeys.save);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(storeSettings.writes, ['saveSchedule']);
      expect(storeSettings.closed.value, {nov16});
    });
  });
}
