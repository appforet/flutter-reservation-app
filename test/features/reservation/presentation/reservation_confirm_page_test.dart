import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_placeholder.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_complete_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_summary_card.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_availability_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fake_reservation_repository.dart';

const _customer = AuthUser(
  uid: 'c1',
  isAnonymous: true,
  displayName: 'ゲスト-A1B2',
);

// 既定の今日は 2026-11-12（木）。表の 1 週目は 13 日（金）〜19 日（木）。
const _friday = JstDate(2026, 11, 13);
const _ten = JstTime(10, 0);

const _slotConflict = 'この時間は他の予約が入りました。別の時間をお選びください';
const _saveFailed = '保存できませんでした。通信状況を確認して、もう一度お試しください';
const _upcomingLimit = '予約できるのは同時に 3 件までです';
const _outsideBookingPeriod = '選んだ日時は予約できなくなりました。別の日時をお選びください';
const _menuChanged = 'メニューの内容が変わりました。もう一度お選びください';

/// メニュー選択 → 日時選択 → 内容の確認まで進む。[date] が 2 週目以降なら、
/// 「次の週へ」で週を進めてから選ぶ。
Future<AppHarness> _openConfirm(
  WidgetTester tester, {
  JstDate date = _friday,
  JstTime time = _ten,
  FakeReservationRepository? reservations,
  FakeAvailabilityRepository? availability,
  FakeMenuRepository? menus,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _customer),
    reservations: reservations,
    availability: availability,
    menus: menus,
  );
  await app.open('/reserve');
  await app.tap(MenuSelectionKeys.card('zenshin-60'));
  final weeks = _friday.daysUntil(date) ~/ 7;
  for (var i = 0; i < weeks; i++) {
    await app.tap(DatetimeSelectionKeys.nextWeek);
  }
  await app.tap(WeekTableKeys.cell(date, time));
  expect(app.location, '/reserve/confirm');
  return app;
}

Future<void> _confirm(AppHarness app) =>
    app.tap(ReservationConfirmKeys.confirmButton);

bool _confirmEnabled(WidgetTester tester) =>
    tester
        .widget<ButtonStyleButton>(
          find.byKey(ReservationConfirmKeys.confirmButton),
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

Color _errorColor(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).last)).colorScheme.error;

void main() {
  group('内容の確認', () {
    testWidgets('上にメニューの画像の枠と名前・所要時間、その下に日時と料金、画面下部に「予約を確定する」が出る', (
      tester,
    ) async {
      await _openConfirm(tester);

      expect(find.text('予約の内容を確認してください'), findsOneWidget);
      expect(find.byType(MenuImagePlaceholder), findsOneWidget);
      expect(_text(tester, ReservationSummaryKeys.menuName), '全身整体');
      expect(_text(tester, ReservationSummaryKeys.duration), '60分');
      expect(_text(tester, ReservationSummaryKeys.date), '2026年11月13日（金）');
      expect(_text(tester, ReservationSummaryKeys.timeRange), '10:00〜11:00');
      expect(_text(tester, ReservationSummaryKeys.price), '6,000円（税込）');
      expect(find.text('予約を確定する'), findsOneWidget);

      // 上から、画像と名前 → 日時 → 料金 → ボタンの順に並ぶ。
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      expect(
        top(find.byKey(ReservationSummaryKeys.menuName)),
        lessThan(top(find.byKey(ReservationSummaryKeys.date))),
      );
      expect(
        top(find.byKey(ReservationSummaryKeys.date)),
        lessThan(top(find.byKey(ReservationSummaryKeys.price))),
      );
      expect(
        top(find.byKey(ReservationSummaryKeys.price)),
        lessThan(top(find.byKey(ReservationConfirmKeys.confirmButton))),
      );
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
      expect(created.customerName, 'ゲスト-A1B2');
      expect(created.staffMemberId, seedStaffMember.id);
      expect(created.menu, seedMenus[0]);
      expect(created.startAt, _friday.at(_ten));
    });

    testWidgets('成功すると完了画面に「予約が完了しました」・予約内容・「予約一覧を見る」が出る', (
      tester,
    ) async {
      final app = await _openConfirm(tester);

      await _confirm(app);

      expect(app.location, '/reserve/complete');
      expect(find.text('予約が完了しました'), findsOneWidget);
      expect(find.byType(MenuImagePlaceholder), findsOneWidget);
      expect(_text(tester, ReservationSummaryKeys.menuName), '全身整体');
      expect(_text(tester, ReservationSummaryKeys.date), '2026年11月13日（金）');
      expect(_text(tester, ReservationSummaryKeys.timeRange), '10:00〜11:00');
      expect(_text(tester, ReservationSummaryKeys.price), '6,000円（税込）');
      // 完了画面には手順の表示を出さない。
      expect(find.text('確認'), findsNothing);

      await app.tap(ReservationCompleteKeys.viewReservations);
      expect(app.location, '/reservations');
    });

    testWidgets('完了画面の「戻る」はメニュー選択に戻り、内容の確認に戻って再度確定できない（要件 28）', (
      tester,
    ) async {
      final app = await _openConfirm(tester);
      await _confirm(app);

      await app.tap(ReservationCompleteKeys.back);
      expect(app.location, '/reserve');
      expect(find.byKey(MenuSelectionKeys.card('zenshin-60')), findsOneWidget);

      // ブラウザの「戻る」などで内容の確認の URL を開いても、メニュー選択に戻る。
      await app.open('/reserve/confirm');
      expect(app.location, '/reserve');
      await app.open('/reserve/datetime');
      expect(app.location, '/reserve');
      expect(app.reservations.createCalls, 1);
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
      await app.tap(ReservationCompleteKeys.back);

      await app.tap(MenuSelectionKeys.card('zenshin-60'));

      expect(app.location, '/reserve/datetime');
      expect(
        app.container.read(reservationFlowProvider),
        ReservationDraft(menu: seedMenus[0]),
      );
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

  group('枠の競合（要件 31）', () {
    testWidgets('案内を出して、選んでいたメニューのまま、その日を含む週の表に戻る', (
      tester,
    ) async {
      // 2 週目（20 日〜26 日）の日を選ぶ。
      const date = JstDate(2026, 11, 24);
      final reservations = FakeReservationRepository()
        ..nextCreateError = const WriteConflictException();
      final app = await _openConfirm(
        tester,
        date: date,
        reservations: reservations,
      );

      await _confirm(app);

      expect(app.location, '/reserve/datetime');
      expect(_snackBar(tester).text, _slotConflict);
      expect(_snackBar(tester).color, _errorColor(tester));
      // その日を含む週（20 日〜26 日）が開く。
      expect(find.byKey(WeekTableKeys.header(date)), findsOneWidget);
      expect(
        find.byKey(WeekTableKeys.header(const JstDate(2026, 11, 20))),
        findsOneWidget,
      );
      expect(find.byKey(WeekTableKeys.header(_friday)), findsNothing);
      // 選んでいたメニューのまま。
      expect(find.text('全身整体'), findsOneWidget);
      expect(app.container.read(reservationFlowProvider).menu, seedMenus[0]);
    });

    testWidgets('他の人が先に入れた枠は、戻った表で ○ ではなくなる', (tester) async {
      final reservations = FakeReservationRepository();
      final app = await _openConfirm(tester, reservations: reservations);
      // 確認している間に、他の人が同じ時間を予約した。
      reservations.nextCreateError = const WriteConflictException();
      app.availability.book(_friday.at(_ten), 60, reservationId: 'other');

      await _confirm(app);

      expect(app.location, '/reserve/datetime');
      expect(
        find.descendant(
          of: find.byKey(WeekTableKeys.cell(_friday, _ten)),
          matching: find.text('×'),
        ),
        findsOneWidget,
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
      expect(_text(tester, ReservationSummaryKeys.menuName), '全身整体');
      expect(_text(tester, ReservationSummaryKeys.timeRange), '10:00〜11:00');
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
      expect(_text(tester, ReservationSummaryKeys.menuName), '全身整体');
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

  testWidgets('認証の失効のエラーで、ログイン画面に戻る（要件 63）', (tester) async {
    final reservations = FakeReservationRepository()
      ..nextCreateError = const WriteSessionExpiredException();
    final app = await _openConfirm(tester, reservations: reservations);

    await _confirm(app);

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
    // 期間を求め直した 1 週目（14 日から）が開く。
    expect(find.byKey(WeekTableKeys.header(_friday)), findsNothing);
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

    testWidgets('処理中に別のタブに移っても、予約ができたら流れを完了にする', (tester) async {
      final reservations = FakeReservationRepository()
        ..createGate = Completer<void>();
      final app = await _openConfirm(tester, reservations: reservations);

      await tester.tap(find.byKey(ReservationConfirmKeys.confirmButton));
      await tester.pump();
      await app.tap(AppTabKeys.customerReservations);
      expect(app.location, '/reservations');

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
      // 進行表示が出ていると pumpAndSettle が 15 秒のタイムアウトまで時間を
      // 進めてしまうので、画面の切り替えの動きの分だけ待つ。
      final cell = find.byKey(
        WeekTableKeys.cell(_friday, const JstTime(11, 0)),
      );
      await tester.ensureVisible(cell);
      await tester.tap(cell);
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
      expect(_text(tester, ReservationSummaryKeys.timeRange), '11:00〜12:30');

      // 新しい選択は、ふつうに確定できる。
      await _confirm(app);
      expect(app.location, '/reserve/complete');
      expect(_text(tester, ReservationSummaryKeys.menuName), seedMenus[1].name);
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
