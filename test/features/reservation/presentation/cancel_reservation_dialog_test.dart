import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/cancel_reservation_dialog.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

Reservation _reservation({String customerName = ''}) => Reservation(
  id: 'r1',
  menuName: '全身整体',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: DateTime.parse('2026-11-13T10:00:00+09:00'),
  status: ReservationStatus.booked,
  customerName: customerName,
);

Future<void> _pump(WidgetTester tester, Widget dialog) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light(),
    locale: const Locale('ja'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: dialog),
  ),
);

void main() {
  testWidgets('スタッフの確認（A-06）の題名は、お客さんの名前入り', (tester) async {
    await _pump(
      tester,
      CancelReservationDialog(
        reservation: _reservation(customerName: '高橋 誠'),
        byStaff: true,
      ),
    );

    expect(find.text('高橋 誠 様の予約をキャンセル'), findsOneWidget);
  });

  testWidgets('お名前のない予約では、スタッフの確認の題名は「予約をキャンセル」', (tester) async {
    await _pump(
      tester,
      CancelReservationDialog(reservation: _reservation(), byStaff: true),
    );

    expect(find.text('予約をキャンセル'), findsOneWidget);
    expect(find.textContaining('様の予約'), findsNothing);
    expect(find.text('11月13日（金）10:00〜'), findsOneWidget);
  });
}
