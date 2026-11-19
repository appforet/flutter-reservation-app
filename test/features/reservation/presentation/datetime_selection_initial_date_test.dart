import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/domain/auth_repository.dart';
import 'package:reservation_app/features/reservation/domain/availability_repository.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';
import 'package:reservation_app/features/store_settings/domain/store_settings_repository.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_availability_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/fixed_clock.dart';

void main() {
  testWidgets('指定した日を含む週を開ける（確定の時点で埋まっていたときに使う）', (tester) async {
    final container = ProviderContainer.test(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
        storeSettingsRepositoryProvider.overrideWithValue(
          FakeStoreSettingsRepository(),
        ),
        availabilityRepositoryProvider.overrideWithValue(
          FakeAvailabilityRepository(),
        ),
        clockProvider.overrideWithValue(FixedClock(defaultTestNow)),
      ],
    );
    container.read(reservationFlowProvider.notifier).selectMenu(seedMenus[0]);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          // 今日は 11-12。翌日を 1 日目として区切ると、12-01 は 11-27〜12-03 の週。
          home: DatetimeSelectionPage(initialDate: JstDate(2026, 12, 1)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(WeekTableKeys.header(const JstDate(2026, 11, 27))),
      findsOneWidget,
    );
    expect(
      find.byKey(WeekTableKeys.header(const JstDate(2026, 11, 13))),
      findsNothing,
    );
  });
}
