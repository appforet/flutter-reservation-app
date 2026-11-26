import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_section.dart';
import 'package:reservation_app/features/store_settings/presentation/closed_days_section.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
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
    testWidgets('上部バーに「営業時間・予約枠」と「管理者」の印を出し、アカウントのメニューは出さない', (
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
      expect(find.byType(AccountMenuButton), findsNothing);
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

    testWidgets('後続の Spec で足すもの（予約枠の間隔・受付の期間・締切・キャンセルの期限・受付停止）は出さない', (
      tester,
    ) async {
      await _openSchedule(tester);

      for (final text in [
        '予約枠の間隔',
        '予約を受け付ける期間',
        '当日予約の締切',
        'キャンセル受付期限',
        '臨時休業・受付停止',
        '休業日・停止時間を追加',
      ]) {
        expect(find.text(text), findsNothing, reason: text);
      }
    });

    testWidgets('戻るを押すと、設定の項目一覧に戻る', (tester) async {
      final app = await _openSchedule(tester);

      await app.tap(AppTopBarKeys.back);

      expect(app.location, AppRoutes.staffSettings);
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
}
