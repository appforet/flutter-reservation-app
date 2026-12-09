import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_complete_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_summary_card.dart';
import 'package:reservation_app/features/reservation/presentation/slot_conflict_dialog.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_availability_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';

const _customer = AuthUser(
  uid: 'c1',
  isAnonymous: true,
  displayName: 'ゲスト-A1B2',
);

// 既定の今日は 2026-11-12（木）。表の 1 週目は 13 日（金）〜19 日（木）。
const _friday = JstDate(2026, 11, 13);
const _ten = JstTime(10, 0);

// 表の 2 週目（20 日〜26 日）の日。
const _secondWeekDay = JstDate(2026, 11, 24);

const _saveFailed = '保存できませんでした。通信状況を確認して、もう一度お試しください';
const _upcomingLimit = '予約できるのは同時に 3 件までです';
const _outsideBookingPeriod = '選んだ日時は予約できなくなりました。別の日時をお選びください';
const _menuChanged = 'メニューの内容が変わりました。もう一度お選びください';

/// メニュー選択 → 日時選択 → 内容の確認まで進む。[date] が 2 週目以降なら、
/// 「次の週」で週を進めてから選ぶ。
Future<AppHarness> _openConfirm(
  WidgetTester tester, {
  JstDate date = _friday,
  JstTime time = _ten,
  FakeReservationRepository? reservations,
  FakeAvailabilityRepository? availability,
  FakeMenuRepository? menus,
  FakeStoreSettingsRepository? storeSettings,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _customer),
    reservations: reservations,
    availability: availability,
    menus: menus,
    storeSettings: storeSettings,
  );
  await app.open('/reserve');
  await app.tap(MenuSelectionKeys.card('zenshin-60'));
  await app.tap(MenuSelectionKeys.next);
  final weeks = _friday.daysUntil(date) ~/ 7;
  for (var i = 0; i < weeks; i++) {
    await app.tap(DatetimeSelectionKeys.nextWeek);
  }
  await app.tap(WeekTableKeys.cell(date, time));
  await app.tap(DatetimeSelectionKeys.next);
  expect(app.location, '/reserve/confirm');
  return app;
}

/// 「予約する」タブのメニュー選択 → 日時選択まで進む。
Future<AppHarness> _openDatetime(WidgetTester tester) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _customer),
  );
  await app.open('/reserve');
  await app.tap(MenuSelectionKeys.card('zenshin-60'));
  await app.tap(MenuSelectionKeys.next);
  expect(app.location, '/reserve/datetime');
  return app;
}

/// いまの画面で、ブラウザの履歴に残るもの（URL と、画面の重なり）。
RouteInformation _historyEntry(AppHarness app) => app
    .router
    .routeInformationParser
    .restoreRouteInformation(app.router.routerDelegate.currentConfiguration)!;

/// ブラウザの「戻る」で、履歴の [entry] に戻す。
Future<void> _browserBack(AppHarness app, RouteInformation entry) async {
  await app.router.routeInformationProvider.didPushRouteInformation(entry);
  await app.tester.pumpAndSettle();
}

/// これから、ブラウザの履歴に書かれるもの（`replace` が `true` なら、いまの項目と
/// 置き換える。`false` なら、新しい項目を足す）。
List<Map<Object?, Object?>> _recordHistoryWrites(WidgetTester tester) {
  final writes = <Map<Object?, Object?>>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.navigation,
    (call) async {
      if (call.method == 'routeInformationUpdated') {
        writes.add(call.arguments as Map<Object?, Object?>);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.navigation,
      null,
    ),
  );
  return writes;
}

Future<void> _confirm(AppHarness app) =>
    app.tap(ReservationConfirmKeys.confirmButton);

bool _confirmEnabled(WidgetTester tester) =>
    tester
        .widget<ButtonStyleButton>(
          find.descendant(
            of: find.byKey(ReservationConfirmKeys.confirmButton),
            matching: find.byType(FilledButton),
          ),
        )
        .onPressed !=
    null;

String _text(WidgetTester tester, Key key) =>
    tester.widget<Text>(find.byKey(key)).data!;

/// 画面下部の通知（SnackBar）の文言と色。
({String text, Color? color}) _snackBar(WidgetTester tester) {
  final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
  final text = tester.widget<Text>(
    find.descendant(of: find.byType(SnackBar), matching: find.byType(Text)),
  );
  return (
    text: text.data!,
    color: snackBar.backgroundColor,
  );
}

/// 失敗の通知の地の色（T-07 の danger）。
Color _errorColor(WidgetTester tester) => AppColors.danger;

void main() {
  group('内容の確認', () {
    testWidgets('日時・メニュー・料金・お名前が上から並び、画面下部に「予約を確定する」が出る', (
      tester,
    ) async {
      await _openConfirm(tester);

      expect(find.text('内容をご確認ください'), findsOneWidget);
      expect(
        _text(tester, ReservationSummaryKeys.dateTime),
        '11月13日（金）10:00〜11:00',
      );
      expect(_text(tester, ReservationSummaryKeys.menuName), '全身整体（60分）');
      expect(
        _text(tester, ReservationSummaryKeys.price),
        '¥6,000（税込）・店頭でお支払い',
      );
      // お名前はプロフィールから出す（#134 要件 4・10）。
      expect(_text(tester, ReservationSummaryKeys.customerName), 'ゲスト　A1B2 様');
      expect(find.text('予約を確定する'), findsOneWidget);
      // 後続の Spec で足すもの（電話番号・ご要望・ご予約前の注意と同意）は出さない。
      for (final text in ['電話番号', 'ご要望・気になるところ（任意）', 'ご予約前にお読みください']) {
        expect(find.text(text), findsNothing);
      }
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(TextField), findsNothing);

      // 上から、日時 → メニュー → 料金 → お名前 → ボタンの順に並ぶ。
      double top(Key key) => tester.getTopLeft(find.byKey(key)).dy;
      final order = [
        ReservationSummaryKeys.dateTime,
        ReservationSummaryKeys.menuName,
        ReservationSummaryKeys.price,
        ReservationSummaryKeys.customerName,
        ReservationConfirmKeys.confirmButton,
      ].map(top).toList();
      expect(order, orderedEquals([...order]..sort()));
    });

    group('キャンセル受付期限の 1 行（#112 要件 17・20・21）', () {
      for (final (hour, time) in [
        (12, '11:59'),
        (18, '17:59'),
        (24, '23:59'),
      ]) {
        testWidgets('前日$hour時の設定なら、カードの下に「キャンセルは前日 $time までアプリから行えます」', (
          tester,
        ) async {
          await _openConfirm(
            tester,
            storeSettings: FakeStoreSettingsRepository(
              rules: BookingRules.defaults.copyWith(
                customerCancelDeadlineHour: hour,
              ),
            ),
          );

          expect(
            _text(tester, ReservationConfirmKeys.cancelDeadline),
            'キャンセルは前日 $time までアプリから行えます',
          );
          expect(
            tester
                .getTopLeft(find.byKey(ReservationConfirmKeys.cancelDeadline))
                .dy,
            greaterThan(
              tester.getBottomLeft(find.byType(ReservationSummaryCard)).dy,
            ),
          );
        });
      }

      testWidgets('「ご予約前の注意」の一覧と「変更」の言葉は出さない', (tester) async {
        await _openConfirm(tester);

        expect(
          _text(tester, ReservationConfirmKeys.cancelDeadline),
          isNot(contains('変更')),
        );
        expect(find.textContaining('ご予約前'), findsNothing);
      });

      testWidgets('設定を読めないときは、1 行の場所に「再試行」を出し、既定の値の時刻は出さない', (
        tester,
      ) async {
        final storeSettings = FakeStoreSettingsRepository();
        final app = await _openConfirm(tester, storeSettings: storeSettings);
        // 日時選択も設定を読むので、確認の画面に来てから読めなくする。
        storeSettings.bookingRules
          ..error = Exception('unavailable')
          ..emitError(Exception('unavailable'));
        await tester.pumpAndSettle();

        expect(find.byKey(ReservationConfirmKeys.cancelDeadline), findsNothing);
        expect(find.byKey(AsyncSectionKeys.retry), findsOneWidget);
        // 「予約を確定する」はこの設定によらないので、そのまま押せる。
        expect(_confirmEnabled(tester), isTrue);

        storeSettings.bookingRules.error = null;
        await app.tap(AsyncSectionKeys.retry);

        expect(
          _text(tester, ReservationConfirmKeys.cancelDeadline),
          'キャンセルは前日 23:59 までアプリから行えます',
        );
      });
    });

    testWidgets('予約日の年が今年と違うときは、日時に年を付ける（年をまたぐ予約）', (tester) async {
      // 日本時間 2026-12-26 0:00。最初の週は今日（12-26）〜2027-01-01。
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
        now: DateTime.utc(2026, 12, 25, 15),
      );
      await app.open('/reserve');
      await app.tap(MenuSelectionKeys.card('zenshin-60'));
      await app.tap(MenuSelectionKeys.next);

      await app.tap(WeekTableKeys.cell(const JstDate(2026, 12, 29), _ten));
      await app.tap(DatetimeSelectionKeys.next);
      expect(
        _text(tester, ReservationSummaryKeys.dateTime),
        '12月29日（火）10:00〜11:00',
        reason: '今年の予約には年を付けない',
      );

      await app.tap(AppTopBarKeys.back);
      await app.tap(WeekTableKeys.cell(const JstDate(2027, 1, 1), _ten));
      await app.tap(DatetimeSelectionKeys.next);
      expect(
        _text(tester, ReservationSummaryKeys.dateTime),
        '2027年1月1日（金）10:00〜11:00',
      );
    });

    testWidgets('予約の内容のカードは、読み上げで「予約の内容」のまとまりになる', (tester) async {
      final semantics = tester.ensureSemantics();
      await _openConfirm(tester);

      expect(find.bySemanticsLabel('予約の内容'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('作ったあとにプロフィールのドキュメントがなくなったら、お名前の行を出さず、「予約を確定する」を押せず、作り直さない', (
      tester,
    ) async {
      final app = await _openConfirm(tester);
      expect(_confirmEnabled(tester), isTrue);

      app.profiles.deleteProfile('c1');
      await tester.pumpAndSettle();

      expect(app.location, '/reserve/confirm');
      expect(find.byKey(ReservationSummaryKeys.customerName), findsNothing);
      expect(find.textContaining('様'), findsNothing);
      expect(_confirmEnabled(tester), isFalse);
      await tester.tap(
        find.byKey(ReservationConfirmKeys.confirmButton),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(app.reservations.createCalls, 0);
      expect(app.profiles.createCalls, hasLength(1));
    });

    testWidgets('上部バーの「戻る」で日時選択に戻る', (tester) async {
      final app = await _openConfirm(tester);

      await app.tap(AppTopBarKeys.back);

      expect(app.location, '/reserve/datetime');
    });

    testWidgets('「予約を確定する」を押すまで、リポジトリの読み書きを呼ばない', (tester) async {
      final app = await _openConfirm(tester);

      expect(app.reservations.createCalls, 0);
      expect(app.reservations.fetchCalls, 0);
    });

    testWidgets('処理中はボタンを押せず、進行表示が出る', (tester) async {
      final reservations = FakeReservationRepository()
        ..createGate = Completer<void>();
      final app = await _openConfirm(tester, reservations: reservations);

      await tester.tap(find.byKey(ReservationConfirmKeys.confirmButton));
      await tester.pump();

      expect(_confirmEnabled(tester), isFalse);
      expect(find.byKey(ReservationConfirmKeys.progress), findsOneWidget);

      reservations.createGate!.complete();
      await tester.pumpAndSettle();
      expect(app.location, '/reserve/complete');
    });

    testWidgets('「予約を確定する」の二度押しで、予約の作成は 1 回しか呼ばれない（要件 30）', (
      tester,
    ) async {
      final reservations = FakeReservationRepository()
        ..createGate = Completer<void>();
      await _openConfirm(tester, reservations: reservations);

      final button = find.byKey(ReservationConfirmKeys.confirmButton);
      // 描画が追いつく前の 2 回目と、処理中（押せない状態）の 3 回目。
      await tester.tap(button);
      await tester.tap(button);
      await tester.pump();
      await tester.tap(button, warnIfMissed: false);
      await tester.pump();

      reservations.createGate!.complete();
      await tester.pumpAndSettle();

      expect(reservations.createCalls, 1);
      expect(reservations.created, hasLength(1));
    });
  });

  group('予約の作成', () {
    testWidgets('予約した時点のメニューとお客さんのお名前を写し、担当者に予約する', (tester) async {
      final app = await _openConfirm(tester);

      await _confirm(app);

      final created = app.reservations.created.values.single;
      expect(created.customerUid, 'c1');
      // 表示名ではなく、プロフィールのお名前を写す（#134 要件 4）。
      expect(created.customerName, 'ゲスト　A1B2');
      expect(created.staffMemberId, seedStaffMember.id);
      expect(created.menu, seedMenus[0]);
      expect(created.startAt, _friday.at(_ten));
    });

    testWidgets('成功すると完了画面に「ご予約が確定しました」・日時とメニュー・「ホームに戻る」が出る', (
      tester,
    ) async {
      final app = await _openConfirm(tester);

      await _confirm(app);

      expect(app.location, '/reserve/complete');
      expect(find.text('ご予約が確定しました'), findsOneWidget);
      expect(find.text('当日お会いできるのを楽しみにしています。'), findsOneWidget);
      expect(
        _text(tester, ReservationSummaryKeys.dateTime),
        '11月13日（金）10:00〜11:00',
      );
      expect(_text(tester, ReservationSummaryKeys.menuName), '全身整体（60分）');
      expect(find.byKey(ReservationSummaryKeys.price), findsNothing);
      // 完了画面には手順の表示と上部のバーを出さない。
      expect(find.text('確認'), findsNothing);
      expect(find.byType(AppTopBar), findsNothing);
      // 後続の Spec で足すもの（確認メール・カレンダーに追加）は出さない。
      expect(find.textContaining('確認メール'), findsNothing);
      expect(find.text('カレンダーに追加'), findsNothing);

      await app.tap(ReservationCompleteKeys.backToHome);
      expect(app.location, '/home');
    });

    testWidgets('完了画面から端末の「戻る」でメニュー選択に戻り、内容の確認に戻って再度確定できない（要件 28）', (
      tester,
    ) async {
      final app = await _openConfirm(tester);
      await _confirm(app);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(app.location, '/reserve');
      expect(find.byKey(MenuSelectionKeys.card('zenshin-60')), findsOneWidget);

      // ブラウザの「戻る」などで内容の確認の URL を開いても、メニュー選択に戻る。
      await app.open('/reserve/confirm');
      expect(app.location, '/reserve');
      await app.open('/reserve/datetime');
      expect(app.location, '/reserve');
      expect(app.reservations.createCalls, 1);
    });

    // ブラウザの「戻る」は、履歴に残した画面の重なり（メニュー選択の上に push で積んだ
    // 日時選択・内容の確認）を、そのまま戻そうとする。URL はメニュー選択のままなので、
    // URL だけを見る振り分けでは止まらない（#233）。
    testWidgets('完了のあとにブラウザの「戻る」を押しても、内容の確認には戻らず、メニュー選択に移る', (
      tester,
    ) async {
      final app = await _openConfirm(tester);
      final history = _historyEntry(app);
      await _confirm(app);
      expect(app.location, '/reserve/complete');

      // 内容の確認は、1 コマも作らない。履歴から戻した画面は、最初は画面の外
      // （offstage）で作られるので、それも数える。
      final confirmPage = find.byType(
        ReservationConfirmPage,
        skipOffstage: false,
      );
      await app.router.routeInformationProvider.didPushRouteInformation(
        history,
      );
      for (var frame = 0; frame < 40; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(confirmPage, findsNothing);
      }
      await tester.pumpAndSettle();

      expect(app.location, '/reserve');
      expect(find.byKey(ReservationConfirmKeys.confirmButton), findsNothing);
      expect(find.byKey(MenuSelectionKeys.card('zenshin-60')), findsOneWidget);
      expect(app.reservations.createCalls, 1);
    });

    // 履歴に足すと、「戻る」のたびに開けない項目に戻っては移されて、予約の流れの前の
    // 画面に戻れなくなる。
    testWidgets('完了のあとにブラウザの「戻る」でメニュー選択に移すとき、履歴には足さずに、'
        '戻した項目と置き換える', (tester) async {
      final app = await _openConfirm(tester);
      final history = _historyEntry(app);
      await _confirm(app);
      final reports = <Map<Object?, Object?>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.navigation,
        (call) async {
          if (call.method == 'routeInformationUpdated') {
            reports.add(call.arguments as Map<Object?, Object?>);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.navigation,
          null,
        ),
      );

      await _browserBack(app, history);

      expect(app.location, '/reserve');
      expect(reports, isNotEmpty);
      expect(reports.last['uri'], '/reserve');
      expect(reports.map((report) => report['replace']), everyElement(isTrue));
    });

    testWidgets('完了のあとにブラウザの「戻る」で日時選択の履歴に戻しても、メニュー選択に移る', (
      tester,
    ) async {
      final app = await _openDatetime(tester);
      final history = _historyEntry(app);
      await app.tap(WeekTableKeys.cell(_friday, _ten));
      await app.tap(DatetimeSelectionKeys.next);
      await _confirm(app);
      expect(app.location, '/reserve/complete');

      await _browserBack(app, history);

      expect(app.location, '/reserve');
      expect(find.byKey(DatetimeSelectionKeys.next), findsNothing);
      expect(find.byKey(MenuSelectionKeys.card('zenshin-60')), findsOneWidget);
    });

    testWidgets('確定する前は、ブラウザの「戻る」で内容の確認から日時選択に戻れる', (tester) async {
      final app = await _openDatetime(tester);
      final history = _historyEntry(app);
      await app.tap(WeekTableKeys.cell(_friday, _ten));
      await app.tap(DatetimeSelectionKeys.next);
      expect(app.location, '/reserve/confirm');

      await _browserBack(app, history);

      expect(app.location, '/reserve/datetime');
      expect(find.byKey(DatetimeSelectionKeys.next), findsOneWidget);
      expect(find.byKey(ReservationConfirmKeys.confirmButton), findsNothing);
    });

    testWidgets('完了画面で端末の「戻る」を押しても、内容の確認には戻らない', (tester) async {
      final app = await _openConfirm(tester);
      await _confirm(app);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(app.location, '/reserve');
      expect(find.byKey(ReservationConfirmKeys.confirmButton), findsNothing);
    });

    testWidgets('完了したあとに同じメニューを選ぶと、日時を選び直す新しい予約になる', (tester) async {
      final app = await _openConfirm(tester);
      await _confirm(app);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 完了した予約のメニューは、選んだままにしない。
      expect(
        tester.widget<Text>(find.byKey(MenuSelectionKeys.selected)).data,
        '未選択',
      );
      await app.tap(MenuSelectionKeys.card('zenshin-60'));
      await app.tap(MenuSelectionKeys.next);

      expect(app.location, '/reserve/datetime');
      expect(
        app.container.read(reservationFlowProvider),
        ReservationDraft(menu: seedMenus[0]),
      );
    });
  });

  // 日時選択の URL（`/reserve/datetime`）の上に内容の確認を積んだ履歴は、完了のあとに
  // 戻すと、URL の振り分けがメニュー選択に移す。このとき履歴に新しい項目を足すと、
  // 「戻る」のたびに同じ項目に戻っては移されて、その前の画面に戻れなくなる（#247）。
  group('完了のあとにブラウザの「戻る」を押し続けると、予約の流れの前の画面に戻れる（#247）', () {
    /// 履歴の [entry] に戻すと、メニュー選択に移り、履歴には足さずに置き換える。
    Future<void> expectReplacedByMenuSelection(
      AppHarness app,
      RouteInformation entry,
    ) async {
      final writes = _recordHistoryWrites(app.tester);
      await _browserBack(app, entry);
      expect(app.location, '/reserve');
      expect(find.byKey(MenuSelectionKeys.card('zenshin-60')), findsOneWidget);
      expect(writes, isNotEmpty);
      expect(writes.last['uri'], '/reserve');
      expect(writes.map((write) => write['replace']), everyElement(isTrue));
    }

    testWidgets('ホームのメニューのカードから入ったとき', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
      );
      expect(app.location, '/home');
      final home = _historyEntry(app);
      await app.tap(HomeKeys.menuCard('zenshin-60'));
      expect(app.router.state.uri.toString(), '/reserve/datetime');
      final datetime = _historyEntry(app);
      await app.tap(WeekTableKeys.cell(_friday, _ten));
      await app.tap(DatetimeSelectionKeys.next);
      expect(app.location, '/reserve/confirm');
      final confirm = _historyEntry(app);
      await _confirm(app);
      expect(app.location, '/reserve/complete');

      // 「戻る」を 1 回ずつ押す: 内容の確認 → 日時選択 → ホームの履歴に戻る。
      await expectReplacedByMenuSelection(app, confirm);
      await expectReplacedByMenuSelection(app, datetime);
      await _browserBack(app, home);
      expect(app.location, '/home');
      expect(app.reservations.createCalls, 1);
    });

    // 置き換えの指示（Router.neglect）は、次に履歴へ書くときまで残る。開けない項目に
    // 戻しても画面が変わらないとき（すでにメニュー選択にいるとき）に、指示が残って、
    // 関係のない次の移動まで置き換えにしないことを確かめる。
    testWidgets('開けない履歴に戻したあとの、ふつうの移動は、履歴に足す', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
      );
      await app.tap(HomeKeys.menuCard('zenshin-60'));
      final datetime = _historyEntry(app);
      await app.tap(WeekTableKeys.cell(_friday, _ten));
      await app.tap(DatetimeSelectionKeys.next);
      final confirm = _historyEntry(app);
      await _confirm(app);
      await _browserBack(app, confirm);
      // 2 回目は、メニュー選択からメニュー選択に移るので、画面は変わらない。
      await _browserBack(app, datetime);
      expect(app.location, '/reserve');

      final writes = _recordHistoryWrites(tester);
      await app.tap(AppTabKeys.customerHome);

      expect(app.location, '/home');
      expect(writes.last['uri'], '/home');
      expect(writes.last['replace'], isFalse);
    });

    testWidgets('「予約する」タブから入り、枠の競合で日時選択に戻ってから確定したとき', (tester) async {
      final reservations = FakeReservationRepository()
        ..nextCreateError = const WriteConflictException();
      final app = await _openConfirm(tester, reservations: reservations);
      await _confirm(app);
      await app.tap(SlotConflictDialog.confirmKey);
      expect(app.location, '/reserve/datetime');
      final datetime = _historyEntry(app);
      await app.tap(WeekTableKeys.cell(_friday, _ten));
      await app.tap(DatetimeSelectionKeys.next);
      expect(app.location, '/reserve/confirm');
      final confirm = _historyEntry(app);
      await _confirm(app);
      expect(app.location, '/reserve/complete');

      await expectReplacedByMenuSelection(app, confirm);
      await expectReplacedByMenuSelection(app, datetime);
    });
  });

  group('同時 3 件の上限（要件 21）', () {
    Reservation reservation(int day, {ReservationStatus? status}) =>
        Reservation(
          id: 'r$day',
          menuName: '全身整体',
          durationMinutes: 60,
          priceYen: 6000,
          startAt: _friday.addDays(day).at(_ten),
          status: status ?? ReservationStatus.booked,
        );

    testWidgets('これからの予約が 3 件あると、「予約できるのは同時に 3 件までです」と出て、予約されない', (
      tester,
    ) async {
      final app = await _openConfirm(
        tester,
        reservations: FakeReservationRepository(
          reservations: [reservation(1), reservation(2), reservation(3)],
        ),
      );

      await _confirm(app);

      expect(app.reservations.createCalls, 0);
      expect(app.location, '/reserve/confirm');
      expect(_snackBar(tester).text, _upcomingLimit);
      expect(_snackBar(tester).color, _errorColor(tester));
    });

    testWidgets('キャンセル済みを除いて 2 件なら、予約できる', (tester) async {
      final app = await _openConfirm(
        tester,
        reservations: FakeReservationRepository(
          reservations: [
            reservation(1),
            reservation(2),
            reservation(3, status: ReservationStatus.cancelled),
          ],
        ),
      );

      await _confirm(app);

      expect(app.reservations.created, hasLength(1));
      expect(app.location, '/reserve/complete');
    });
  });

  group('枠の競合（要件 31、#87 要件 35）', () {
    /// 2 週目（20 日〜26 日）の日を選んで確定し、枠の競合にする。
    Future<AppHarness> conflict(WidgetTester tester) async {
      final reservations = FakeReservationRepository()
        ..nextCreateError = const WriteConflictException();
      final app = await _openConfirm(
        tester,
        date: _secondWeekDay,
        reservations: reservations,
      );
      await _confirm(app);
      return app;
    }

    /// 選んでいたメニューのまま、その日を含む週の表に戻り、通知は出ていない。
    void expectBackToDatetime(WidgetTester tester, AppHarness app) {
      expect(find.byType(SlotConflictDialog), findsNothing);
      expect(app.location, '/reserve/datetime');
      expect(find.byType(SnackBar), findsNothing);
      // その日を含む週（20 日〜26 日）が開く。
      expect(find.byKey(WeekTableKeys.header(_secondWeekDay)), findsOneWidget);
      expect(
        find.byKey(WeekTableKeys.header(const JstDate(2026, 11, 20))),
        findsOneWidget,
      );
      expect(find.byKey(WeekTableKeys.header(_friday)), findsNothing);
      // 選んでいたメニューのまま。
      expect(find.text('全身整体（60分）'), findsOneWidget);
      expect(app.container.read(reservationFlowProvider).menu, seedMenus[0]);
    }

    testWidgets('内容の確認の画面に D-05 のダイアログを出し、通知は出さない', (tester) async {
      final app = await conflict(tester);

      expect(app.location, '/reserve/confirm');
      expect(find.byType(SlotConflictDialog), findsOneWidget);
      expect(find.text('この時間は先に予約が入りました'), findsOneWidget);
      expect(find.text('申し訳ありません。別の日時をお選びください。'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(SlotConflictDialog.confirmKey),
          matching: find.text('日時を選び直す'),
        ),
        findsOneWidget,
      );
      expect(find.byType(OutlinedButton), findsNothing);
      final dialog = tester.widget<AppDialog>(find.byType(AppDialog));
      expect(dialog.icon, AppIconGlyph.info);
      expect(dialog.tone, AppDialogTone.caution);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('「日時を選び直す」で、選んでいたメニューのまま、その日を含む週の表に戻る', (
      tester,
    ) async {
      final app = await conflict(tester);

      await app.tap(SlotConflictDialog.confirmKey);

      expectBackToDatetime(tester, app);
    });

    testWidgets('ダイアログの外を押して閉じても、同じく日時選択に戻る', (tester) async {
      final app = await conflict(tester);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expectBackToDatetime(tester, app);
    });

    testWidgets('端末の戻るで閉じても、内容の確認を閉じずに、同じく日時選択に戻る', (tester) async {
      final app = await conflict(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expectBackToDatetime(tester, app);
    });

    testWidgets('他の人が先に入れた枠は、戻った表で ◎ ではなくなり、選んでいないことになる', (
      tester,
    ) async {
      final reservations = FakeReservationRepository();
      final app = await _openConfirm(tester, reservations: reservations);
      // 確認している間に、他の人が同じ時間を予約した。
      reservations.nextCreateError = const WriteConflictException();
      app.availability.book(_friday.at(_ten), 60, reservationId: 'other');

      await _confirm(app);
      await app.tap(SlotConflictDialog.confirmKey);

      expect(app.location, '/reserve/datetime');
      expect(
        find.descendant(
          of: find.byKey(WeekTableKeys.cell(_friday, _ten)),
          matching: find.text('×'),
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(find.byKey(DatetimeSelectionKeys.selected)).data,
        '未選択',
      );
    });
  });

  group('書き込みの失敗（要件 59）', () {
    testWidgets('失敗すると、画面を移動せず案内を出し、選んだ内容は消えない', (tester) async {
      final reservations = FakeReservationRepository()
        ..nextCreateError = const WriteNetworkException();
      final app = await _openConfirm(tester, reservations: reservations);

      await _confirm(app);

      expect(app.location, '/reserve/confirm');
      expect(_snackBar(tester).text, _saveFailed);
      expect(_snackBar(tester).color, _errorColor(tester));
      expect(_text(tester, ReservationSummaryKeys.menuName), '全身整体（60分）');
      expect(
        _text(tester, ReservationSummaryKeys.dateTime),
        '11月13日（金）10:00〜11:00',
      );
      expect(_confirmEnabled(tester), isTrue);

      // 通知が消えてから（ボタンに重なるので）もう一度押せば、予約できる。
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await _confirm(app);
      expect(app.location, '/reserve/complete');
    });

    testWidgets('15 秒たっても完了しないと、画面を移動せず案内を出す', (tester) async {
      final reservations = FakeReservationRepository()
        ..createGate = Completer<void>();
      final app = await _openConfirm(tester, reservations: reservations);

      await tester.tap(find.byKey(ReservationConfirmKeys.confirmButton));
      await tester.pump(const Duration(seconds: 14));
      expect(find.byType(SnackBar), findsNothing);

      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(app.location, '/reserve/confirm');
      expect(_snackBar(tester).text, _saveFailed);
      expect(_text(tester, ReservationSummaryKeys.menuName), '全身整体（60分）');
      expect(_confirmEnabled(tester), isTrue);
    });

    testWidgets('同時 3 件の上限を確かめる読み込みの失敗も、同じ案内を出す', (tester) async {
      final reservations = FakeReservationRepository()
        ..nextFetchError = const WriteNetworkException();
      final app = await _openConfirm(tester, reservations: reservations);

      await _confirm(app);

      expect(app.location, '/reserve/confirm');
      expect(_snackBar(tester).text, _saveFailed);
      expect(reservations.createCalls, 0);
    });
  });

  testWidgets('認証の失効のエラーで、D-11 のダイアログを出し、ボタンを押すとログイン画面に移る（要件 63、#87 要件 36）', (
    tester,
  ) async {
    final reservations = FakeReservationRepository()
      ..nextCreateError = const WriteSessionExpiredException();
    final app = await _openConfirm(tester, reservations: reservations);

    await _confirm(app);

    expect(find.byType(SessionExpiredDialog), findsOneWidget);
    expect(app.auth.calls, isNot(contains('signOut')));
    expect(app.location, '/reserve/confirm');

    await app.tap(SessionExpiredDialog.confirmKey);

    expect(app.auth.calls, contains('signOut'));
    expect(app.location, '/login');
    expect(find.byType(SessionExpiredDialog), findsNothing);
  });

  testWidgets('D-11 は、外を押しても閉じず、端末の戻るでログアウトしてログイン画面に移る', (tester) async {
    final reservations = FakeReservationRepository()
      ..nextCreateError = const WriteSessionExpiredException();
    final app = await _openConfirm(tester, reservations: reservations);
    await _confirm(app);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(SessionExpiredDialog), findsOneWidget);
    expect(app.auth.calls, isNot(contains('signOut')));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(SessionExpiredDialog), findsNothing);
    expect(app.auth.calls, contains('signOut'));
    expect(app.location, '/login');
  });

  testWidgets('内容の確認を開いたまま日本時間の 0:00 を過ぎ、選んだ日が当日になったときは、予約を作らない', (
    tester,
  ) async {
    final app = await _openConfirm(tester);
    // 日本時間 2026-11-13 0:00。選んだ 13 日は当日になり、予約できる期間は 14 日から。
    app.clock.current = DateTime.utc(2026, 11, 12, 15);

    await _confirm(app);

    expect(app.reservations.createCalls, 0);
    expect(app.location, '/reserve/datetime');
    expect(_snackBar(tester).text, _outsideBookingPeriod);
    expect(_snackBar(tester).color, _errorColor(tester));
    // 期間を求め直した 1 週目（今日の 13 日から）が開き、13 日の枠は ◎ ではない。
    expect(
      find.byKey(WeekTableKeys.header(const JstDate(2026, 11, 12))),
      findsNothing,
    );
    expect(find.byKey(WeekTableKeys.header(_friday)), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(WeekTableKeys.cell(_friday, _ten)),
        matching: find.text('◎'),
      ),
      findsNothing,
    );
    expect(
      find.byKey(WeekTableKeys.header(const JstDate(2026, 11, 14))),
      findsOneWidget,
    );
  });

  group('処理中に画面を離れようとしたとき', () {
    testWidgets('処理中は「戻る」で閉じず、完了すると完了画面に移る', (tester) async {
      final reservations = FakeReservationRepository()
        ..createGate = Completer<void>();
      final app = await _openConfirm(tester, reservations: reservations);

      await tester.tap(find.byKey(ReservationConfirmKeys.confirmButton));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(app.location, '/reserve/confirm');

      reservations.createGate!.complete();
      await tester.pumpAndSettle();
      expect(app.location, '/reserve/complete');
    });

    testWidgets('処理中に別のタブに移っても、認証の失効なら移った先で D-11 を出し、ボタンでログアウトする（#87 要件 36）', (
      tester,
    ) async {
      final reservations = FakeReservationRepository()
        ..createGate = Completer<void>();
      final app = await _openConfirm(tester, reservations: reservations);

      await tester.tap(find.byKey(ReservationConfirmKeys.confirmButton));
      await tester.pump();
      await app.tap(AppTabKeys.customerMypage);
      expect(app.location, '/mypage');

      reservations
        ..nextCreateError = const WriteSessionExpiredException()
        ..createGate!.complete();
      await tester.pumpAndSettle();

      expect(app.location, '/mypage');
      expect(find.byType(SessionExpiredDialog), findsOneWidget);
      expect(app.auth.calls, isNot(contains('signOut')));

      await app.tap(SessionExpiredDialog.confirmKey);

      expect(find.byType(SessionExpiredDialog), findsNothing);
      expect(app.auth.calls, contains('signOut'));
      expect(app.location, '/login');
    });

    testWidgets('処理中に別のタブに移っても、予約ができたら流れを完了にする', (tester) async {
      final reservations = FakeReservationRepository()
        ..createGate = Completer<void>();
      final app = await _openConfirm(tester, reservations: reservations);

      await tester.tap(find.byKey(ReservationConfirmKeys.confirmButton));
      await tester.pump();
      await app.tap(AppTabKeys.customerMypage);
      expect(app.location, '/mypage');

      reservations.createGate!.complete();
      await tester.pumpAndSettle();

      expect(reservations.created, hasLength(1));
      expect(app.container.read(reservationFlowProvider).completed, isTrue);
      expect(app.logger.errors, isEmpty);
      // 内容の確認に戻って、もう一度確定することはできない。
      await app.open('/reserve/confirm');
      expect(app.location, '/reserve');
    });
  });

  group('処理中にタブで離れて、別のメニュー・日時を選び直したとき', () {
    /// メニュー X（60 分・10:00）で確定を押し、処理中に「予約する」タブから
    /// メニュー Y（90 分・11:00）を選び直して、内容の確認を開く。
    Future<AppHarness> reselect(
      WidgetTester tester,
      FakeReservationRepository reservations,
    ) async {
      final app = await _openConfirm(tester, reservations: reservations);
      await tester.tap(find.byKey(ReservationConfirmKeys.confirmButton));
      await tester.pump();
      await app.tap(AppTabKeys.customerReserve);
      await app.tap(MenuSelectionKeys.card('zenshin-90'));
      await app.tap(MenuSelectionKeys.next);
      // 進行表示が出ていると pumpAndSettle が 15 秒のタイムアウトまで時間を
      // 進めてしまうので、画面の切り替えの動きの分だけ待つ。
      final cell = find.byKey(
        WeekTableKeys.cell(_friday, const JstTime(11, 0)),
      );
      await tester.ensureVisible(cell);
      await tester.tap(cell);
      await tester.pump();
      await tester.tap(find.byKey(DatetimeSelectionKeys.next));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(app.location, '/reserve/confirm');
      return app;
    }

    testWidgets('新しい内容の確認は、前の流れの処理中の表示にならない', (tester) async {
      final reservations = FakeReservationRepository()
        ..createGate = Completer<void>();
      await reselect(tester, reservations);

      expect(_confirmEnabled(tester), isTrue);
      expect(find.byKey(ReservationConfirmKeys.progress), findsNothing);
      reservations.createGate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('前の流れの確定が失敗しても、新しい内容の確認には案内も移動も出ない', (tester) async {
      final reservations = FakeReservationRepository()
        ..createGate = Completer<void>()
        ..nextCreateError = const WriteConflictException();
      final app = await reselect(tester, reservations);

      reservations.createGate!.complete();
      await tester.pumpAndSettle();

      expect(app.location, '/reserve/confirm');
      expect(find.byType(SnackBar), findsNothing);
      expect(
        _text(tester, ReservationSummaryKeys.dateTime),
        '11月13日（金）11:00〜12:30',
      );

      // 新しい選択は、ふつうに確定できる。
      await _confirm(app);
      expect(app.location, '/reserve/complete');
      expect(
        _text(tester, ReservationSummaryKeys.menuName),
        '${seedMenus[1].name}（90分）',
      );
    });

    testWidgets('前の流れの確定が成功しても、新しい内容の確認は完了にならない', (tester) async {
      final reservations = FakeReservationRepository()
        ..createGate = Completer<void>();
      final app = await reselect(tester, reservations);

      reservations.createGate!.complete();
      await tester.pumpAndSettle();

      expect(reservations.created, hasLength(1));
      expect(app.location, '/reserve/confirm');
      expect(app.container.read(reservationFlowProvider).completed, isFalse);
      expect(_confirmEnabled(tester), isTrue);
    });
  });

  testWidgets('15 秒のタイムアウトのあとに予約ができていても、もう一度押したときに 2 件にならない', (
    tester,
  ) async {
    // これからの予約がすでに 2 件ある（タイムアウトした予約が成立すると 3 件になる）。
    final reservations = FakeReservationRepository(
      reservations: [
        for (final day in [5, 6])
          Reservation(
            id: 'r$day',
            menuName: '全身整体',
            durationMinutes: 60,
            priceYen: 6000,
            startAt: _friday.addDays(day).at(_ten),
            status: ReservationStatus.booked,
          ),
      ],
    )..createGate = Completer<void>();
    final app = await _openConfirm(tester, reservations: reservations);

    await tester.tap(find.byKey(ReservationConfirmKeys.confirmButton));
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(_snackBar(tester).text, _saveFailed);

    // タイムアウトのあとに、1 回目の確定がサーバーで成立した。
    reservations.createGate!.complete();
    await tester.pump();
    expect(reservations.created, hasLength(1));
    // 通知が出きっている間も、そのまま押し直せる（#53）。
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    await _confirm(app);

    expect(app.location, '/reserve/complete');
    // 1 回目の失敗の通知は、完了画面に持ち込まない。
    expect(find.byType(SnackBar), findsNothing);
    expect(reservations.created, hasLength(1));
    expect(reservations.createdIds, ['new-1', 'new-1']);
  });

  group('メニューが変わっていたとき（要件 42・55）', () {
    for (final (label, latest) in [
      ('料金が変わった', seedMenus[0].copyWith(priceYen: 6500)),
      ('名前が変わった', seedMenus[0].copyWith(name: '全身整体（新）')),
      ('所要時間が変わった', seedMenus[0].copyWith(durationMinutes: 90)),
      ('非公開になった', seedMenus[0].copyWith(isPublished: false)),
      ('なくなった', null),
    ]) {
      testWidgets('$label: 予約を作らず、案内を出してメニュー選択に戻る', (tester) async {
        final menus = FakeMenuRepository()
          ..fetchOverrides['zenshin-60'] = latest;
        final app = await _openConfirm(tester, menus: menus);

        await _confirm(app);

        expect(app.reservations.createCalls, 0);
        expect(app.location, '/reserve');
        expect(_snackBar(tester).text, _menuChanged);
        expect(_snackBar(tester).color, _errorColor(tester));
      });
    }
  });
}
