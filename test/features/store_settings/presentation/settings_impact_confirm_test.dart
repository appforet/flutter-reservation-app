import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_page.dart';
import 'package:reservation_app/features/store_settings/presentation/closed_days_page.dart';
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

const _message = 'この変更の対象に予約済みの予約が 2 件あります。予約は自動ではキャンセルされません';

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

/// 休業日の画面で「休業日を追加」を押し、[day] 日を選んで「OK」を押す。
Future<void> _addClosedDay(WidgetTester tester, int day) async {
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
    testWidgets('本文は件数入りの文言、選択肢は「戻る」「保存する」（「保存する」は太字）', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: SettingsImpactDialog(count: 3)),
        ),
      );

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.text('この変更の対象に予約済みの予約が 3 件あります。予約は自動ではキャンセルされません'),
        findsOneWidget,
      );
      expect(_textIn(SettingsImpactDialog.backKey, '戻る'), findsOneWidget);
      expect(_textIn(SettingsImpactDialog.saveKey, '保存する'), findsOneWidget);
      // 「戻る」が左、「保存する」が右（構成案と同じ順）。
      expect(
        tester.getCenter(find.byKey(SettingsImpactDialog.backKey)).dx,
        lessThan(tester.getCenter(find.byKey(SettingsImpactDialog.saveKey)).dx),
      );
      final save = tester.widget<Text>(
        find.descendant(
          of: find.byKey(SettingsImpactDialog.saveKey),
          matching: find.text('保存する'),
        ),
      );
      expect(save.style?.fontWeight, FontWeight.w700);
    });
  });

  group('営業時間の保存', () {
    testWidgets('対象の予約があるときは、保存の前に件数入りの確認を出し、まだ保存しない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffHours,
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
        AppRoutes.staffHours,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await app.tap(BusinessHoursKeys.openSwitch(_friday));
      await app.tap(BusinessHoursKeys.save);
      await app.tap(SettingsImpactDialog.saveKey);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(storeSettings.writes, ['saveBusinessHours']);
      expect(
        storeSettings.businessHours.value.byWeekday[_friday]?.isOpen,
        isFalse,
      );
      expect(_textIn(WriteFeedbackKeys.succeeded, '保存しました'), findsOneWidget);
      expect(reservations.reservations, _reservations());
      expect(reservations.createCalls, 0);
      expect(app.location, AppRoutes.staffHours);
    });

    testWidgets('「戻る」で保存されず、入力した内容が残っている', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffHours,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await app.tap(BusinessHoursKeys.openSwitch(_friday));
      await app.tap(BusinessHoursKeys.save);
      await app.tap(SettingsImpactDialog.backKey);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(storeSettings.writes, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      expect(app.location, AppRoutes.staffHours);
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
        AppRoutes.staffHours,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      // 月曜（定休日）を営業にする。予約のある日にはかからない。
      await app.tap(BusinessHoursKeys.openSwitch(DateTime.monday));
      await app.tap(BusinessHoursKeys.save);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(reservations.fetchBookedCalls, 1);
      expect(storeSettings.writes, ['saveBusinessHours']);
      expect(_textIn(WriteFeedbackKeys.succeeded, '保存しました'), findsOneWidget);
    });

    testWidgets('件数を数える間は、ボタンを押せず進行表示が出る', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository()
        ..fetchBookedGate = Completer<void>();
      final app = await _open(
        tester,
        AppRoutes.staffHours,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();

      expect(find.byKey(BusinessHoursKeys.saving), findsOneWidget);
      await tester.tap(find.byKey(BusinessHoursKeys.save));
      await tester.pump();
      expect(reservations.fetchBookedCalls, 1);

      reservations.fetchBookedGate!.complete();
      await tester.pumpAndSettle();
      expect(storeSettings.writes, ['saveBusinessHours']);
      expect(app.location, AppRoutes.staffHours);
    });

    testWidgets('件数の数え上げが失敗したら、保存せず書き込みの失敗の表示を出し、入力を残す', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      )..nextFetchBookedError = const WriteNetworkException();
      final app = await _open(
        tester,
        AppRoutes.staffHours,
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
      expect(app.location, AppRoutes.staffHours);
      expect(_switchValue(tester, _friday), isFalse);
      expect(app.logger.errors, isNotEmpty);
    });
  });

  group('休業日の追加', () {
    testWidgets('対象の予約があるときは、追加の前に件数入りの確認を出し、まだ追加しない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      await _open(
        tester,
        AppRoutes.staffClosedDays,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await _addClosedDay(tester, 13);

      expect(find.text(_message), findsOneWidget);
      expect(storeSettings.writes, isEmpty);
    });

    testWidgets('「保存する」で追加され、予約は変わらない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffClosedDays,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await _addClosedDay(tester, 13);
      await app.tap(SettingsImpactDialog.saveKey);

      expect(storeSettings.writes, ['addClosedDate:2026-11-13']);
      expect(find.byKey(ClosedDaysKeys.row(_nov13)), findsOneWidget);
      expect(_textIn(WriteFeedbackKeys.succeeded, '保存しました'), findsOneWidget);
      expect(reservations.reservations, _reservations());
      expect(app.location, AppRoutes.staffClosedDays);
    });

    testWidgets('「戻る」で追加されず、元の画面に戻る', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffClosedDays,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await _addClosedDay(tester, 13);
      await app.tap(SettingsImpactDialog.backKey);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(storeSettings.writes, isEmpty);
      expect(find.byKey(ClosedDaysKeys.row(_nov13)), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(app.location, AppRoutes.staffClosedDays);
      // また追加できる。
      expect(
        tester
            .widget<ButtonStyleButton>(find.byKey(ClosedDaysKeys.add))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('対象の予約が 0 件のときは、確認を出さずに追加する', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      await _open(
        tester,
        AppRoutes.staffClosedDays,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await _addClosedDay(tester, 25);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(storeSettings.writes, ['addClosedDate:2026-11-25']);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('件数の数え上げが失敗したら、追加せず書き込みの失敗の表示を出す', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      )..nextFetchBookedError = const WriteNetworkException();
      final app = await _open(
        tester,
        AppRoutes.staffClosedDays,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await _addClosedDay(tester, 13);

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(storeSettings.writes, isEmpty);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(app.location, AppRoutes.staffClosedDays);
    });

    testWidgets('休業日の削除では、予約を数えず確認も出さない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository(closedDates: {_nov13});
      final reservations = FakeReservationRepository(
        reservations: _reservations(),
      );
      final app = await _open(
        tester,
        AppRoutes.staffClosedDays,
        storeSettings: storeSettings,
        reservations: reservations,
      );

      await app.tap(ClosedDaysKeys.remove(_nov13));

      expect(find.byType(SettingsImpactDialog), findsNothing);
      expect(reservations.fetchBookedCalls, 0);
      expect(storeSettings.writes, ['removeClosedDate:2026-11-13']);
    });
  });
}
