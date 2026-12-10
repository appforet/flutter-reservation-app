// E2E テスト（#281 テストの方針 6）: スタッフが営業時間・予約枠の画面で、営業時間・
// 予約の決まり・休業日を変えて「保存する」を押すと、1 回のトランザクションの書き込みが
// セキュリティルールに拒まれず（ログアウトにならず）、3 つとも保存される。
//
// 画面とリポジトリのテスト（test/）は偽物のリポジトリと変換の関数だけを通るので、
// トランザクションの中の読み込みと書き込み（StoreSettingsRepository.saveSchedule）は
// ここでだけ通る。
//
// ほかの E2E（reservation_test.dart は初期データの営業時間・サンプル予約が前提）に
// 影響させないよう、変えるのは、予約にかからないもの（定休日の月曜を営業にする、予約を
// 受け付ける期間を延ばす、これからの予約が入っていない 2 週間後の日を休業日に足す）
// だけにする（予約への影響のダイアログを出さない）。日付は、実行した時点の時計から
// 求める。確かめたら、
// 同じ画面で初期の値に戻して「保存する」を押し、戻ったことも確かめる（途中で止まっても、
// 次の `make seed` で戻る）。
//
// 前提と実行の方法は、reservation_test.dart と同じ（docs/development/development.md）。
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/app_container.dart';
import 'package:reservation_app/core/environment/firebase_emulator_settings.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/welcome_page.dart';
import 'package:reservation_app/features/staff_home/presentation/staff_home_page.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_section.dart';
import 'package:reservation_app/features/store_settings/presentation/closed_days_section.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_page.dart';

import 'support.dart';

/// 初期データの予約を受け付ける期間（tool/firebase/src/seed_data.ts の BOOKING_RULES）。
const _seedBookingDaysAhead = 30;

/// テストで変える、予約を受け付ける期間。
const _changedBookingDaysAhead = 90;

/// 休業日に足す日の、今日からの日数。初期データのサンプル予約（翌日以降の営業する日の
/// 3 日目まで）と、ほかの E2E が入れる予約（翌日からの 1 週間）にかからない日にする。
const _closedDayOffset = 14;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  late String store;

  setUpAll(() async {
    container = createAppContainer();
    // 本物の Firebase には接続しない。
    expect(
      container.read(firebaseEmulatorSettingsProvider),
      isNotNull,
      reason: '--dart-define-from-file=config/dev.json を付けて実行してください',
    );
    await startFirebase(container);
    store = container.read(storeIdProvider);
  });

  tearDownAll(() => container.dispose());

  testWidgets('営業時間・予約の決まり・休業日を変えて「保存する」を押すと、1 回で 3 つとも保存される', (
    tester,
  ) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const App()),
    );
    String location() => container.read(appRouterProvider).state.uri.path;

    // サーバーの設定のドキュメント（キャッシュではなく、サーバーから読む）。
    Future<Map<String, Object?>> serverDoc(String name) async =>
        (await FirebaseFirestore.instance
                .doc('stores/$store/settings/$name')
                .get(const GetOptions(source: Source.server)))
            .data() ??
        const {};

    // 休業日に足す日（実行した時点の日本時間の今日から求める）。
    final today = JstDate.fromInstant(DateTime.now());
    final closedDay = today.addDays(_closedDayOffset);

    /// サーバーに、[closedDay] の休業日のドキュメントがあるか。
    Future<bool> serverClosed() async =>
        (await FirebaseFirestore.instance
                .doc('stores/$store/dateOverrides/${closedDay.toIsoString()}')
                .get(const GetOptions(source: Source.server)))
            .exists;

    /// サーバーの設定が [matches] を満たすまで待つ（書き込みの完了を待つ）。
    Future<void> waitForServer(
      bool Function(
        Map<String, Object?> hours,
        Map<String, Object?> rules, {
        required bool closed,
      })
      matches,
    ) async {
      final deadline = DateTime.now().add(e2eTimeout);
      while (!matches(
        await serverDoc('businessHours'),
        await serverDoc('bookingRules'),
        closed: await serverClosed(),
      )) {
        if (DateTime.now().isAfter(deadline)) {
          fail('$e2eTimeout 待っても、設定が保存されませんでした');
        }
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    bool mondayOpen(Map<String, Object?> hours) =>
        (hours['monday']! as Map<String, Object?>)['isOpen']! as bool;

    bool saveEnabled() =>
        tester
            .widget<ButtonStyleButton>(find.byKey(BusinessHoursKeys.save))
            .onPressed !=
        null;

    // スタッフとして試し、管理者のホームから営業時間・予約枠を開く。
    await tapWhenFound(tester, find.byKey(WelcomeKeys.login));
    await tapWhenFound(tester, find.byKey(LoginPage.tryAsStaffKey));
    await tapWhenFound(tester, find.byKey(StaffHomeKeys.scheduleMenu));
    expect(location(), AppRoutes.staffSchedule);
    final mondaySwitch = find.byKey(
      BusinessHoursKeys.openSwitch(DateTime.monday),
    );
    await pumpUntilFound(tester, mondaySwitch);
    await pumpUntilFound(tester, find.byKey(ScheduleKeys.bookingDaysAhead));
    expect(saveEnabled(), isFalse);

    // 初期データのまま始まる（月曜は定休日、予約を受け付ける期間は 1 か月、休業日はない）。
    final seedRules = await serverDoc('bookingRules');
    expect(mondayOpen(await serverDoc('businessHours')), isFalse);
    expect(seedRules['bookingDaysAhead'], _seedBookingDaysAhead);
    expect(await serverClosed(), isFalse);

    // 月曜を営業にし、予約を受け付ける期間を 3 か月にし、2 週間後の日を休業日に足す。
    // まだ保存しない。
    await tapWhenFound(tester, mondaySwitch);
    await tapWhenFound(tester, find.byKey(ScheduleKeys.bookingDaysAhead));
    await tapWhenFound(
      tester,
      find.byKey(ScheduleKeys.bookingDaysAheadOption(_changedBookingDaysAhead)),
    );
    await tapWhenFound(tester, find.byKey(ClosedDaysKeys.add));
    final picker = find.byType(DatePickerDialog);
    await pumpUntilFound(tester, picker);
    if (closedDay.month != today.month) {
      // 日付の選択は今日の月から始まるので、次の月に送る。
      await tapWhenFound(
        tester,
        find.descendant(of: picker, matching: find.byIcon(Icons.chevron_right)),
      );
    }
    // 日の升は月のページ（PageView）の中にあるので、ensureVisible でページを
    // ずらさないよう、そのまま押す。
    final dayCell = find
        .descendant(of: picker, matching: find.text('${closedDay.day}'))
        .hitTestable();
    await pumpUntilFound(tester, dayCell);
    await tester.tap(dayCell.first);
    await tester.pump(const Duration(milliseconds: 500));
    await tapWhenFound(
      tester,
      find.descendant(of: picker, matching: find.text('OK')),
    );
    await pumpUntilFound(tester, find.byKey(ClosedDaysKeys.row(closedDay)));
    expect(mondayOpen(await serverDoc('businessHours')), isFalse);
    expect(await serverClosed(), isFalse);
    expect(saveEnabled(), isTrue);

    // 「保存する」で、3 つとも保存される。ログアウトにならず、画面にとどまる。
    await tapWhenFound(tester, find.byKey(BusinessHoursKeys.save));
    await waitForServer(
      (hours, rules, {required closed}) =>
          mondayOpen(hours) &&
          rules['bookingDaysAhead'] == _changedBookingDaysAhead &&
          closed,
    );
    await pumpUntilFound(tester, find.byKey(WriteFeedbackKeys.succeeded));
    expect(location(), AppRoutes.staffSchedule);
    final saved = await serverDoc('businessHours');
    expect(saved['monday'], {
      'isOpen': true,
      'openTime': '10:00',
      'closeTime': '19:00',
    });
    // 変えていない項目は、そのまま。
    expect(
      saved['tuesday'],
      {'isOpen': true, 'openTime': '10:00', 'closeTime': '19:00'},
    );
    expect(await serverDoc('bookingRules'), {
      ...seedRules,
      'bookingDaysAhead': _changedBookingDaysAhead,
    });
    await tester.pump(const Duration(seconds: 1));
    expect(saveEnabled(), isFalse);

    // 初期の値に戻して「保存する」を押し、戻ったことを確かめる。
    await tapWhenFound(tester, mondaySwitch);
    await tapWhenFound(tester, find.byKey(ScheduleKeys.bookingDaysAhead));
    await tapWhenFound(
      tester,
      find.byKey(ScheduleKeys.bookingDaysAheadOption(_seedBookingDaysAhead)),
    );
    await tapWhenFound(tester, find.byKey(ClosedDaysKeys.remove(closedDay)));
    expect(find.byKey(ClosedDaysKeys.row(closedDay)), findsNothing);
    await tapWhenFound(tester, find.byKey(BusinessHoursKeys.save));
    await waitForServer(
      (hours, rules, {required closed}) =>
          !mondayOpen(hours) &&
          rules['bookingDaysAhead'] == _seedBookingDaysAhead &&
          !closed,
    );
    expect(await serverDoc('bookingRules'), seedRules);
    expect(location(), AppRoutes.staffSchedule);
  });
}
