import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_tab_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';
import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_display_status_badge.dart';
import 'package:reservation_app/features/staff_home/presentation/staff_home_page.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_availability_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

/// 日本時間 2026-11-20（金）12:40。その週は 11-16（月、定休日）〜11-22（日）。
final DateTime _now = DateTime.parse('2026-11-20T12:40:00+09:00');

Reservation _reservation(
  String id,
  String startAt, {
  int durationMinutes = 60,
  String menuName = '全身整体コース',
  String customerName = '山田 花子',
  ReservationStatus status = ReservationStatus.booked,
}) => Reservation(
  id: id,
  menuName: menuName,
  durationMinutes: durationMinutes,
  priceYen: 6000,
  startAt: DateTime.parse(startAt),
  status: status,
  customerName: customerName,
);

/// 本日の 6 件（うち 1 件はキャンセル済み）と、今週・前後の週の予約。
///
/// 今（12:40）から見て、10:00・11:30 は来店済み、13:00・15:00・18:00 は予約確定。
/// 今週の予約済みの予約は、本日の 5 件と 17 日・22 日の 2 件で 7 件。
List<Reservation> _sampleReservations() => [
  _reservation('t-1800', '2026-11-20T18:00:00+09:00', customerName: '田中 由紀'),
  _reservation(
    't-1000',
    '2026-11-20T10:00:00+09:00',
    durationMinutes: 30,
  ),
  _reservation(
    't-1130',
    '2026-11-20T11:30:00+09:00',
    durationMinutes: 45,
    menuName: '骨盤調整コース',
    customerName: '佐藤 健',
  ),
  _reservation(
    't-1300',
    '2026-11-20T13:00:00+09:00',
    durationMinutes: 30,
    customerName: '鈴木 美咲',
  ),
  _reservation(
    't-1500',
    '2026-11-20T15:00:00+09:00',
    durationMinutes: 90,
    customerName: '高橋 誠',
  ),
  _reservation(
    't-cancelled',
    '2026-11-20T17:00:00+09:00',
    customerName: '伊藤 一郎',
    status: ReservationStatus.cancelled,
  ),
  _reservation('w-tue', '2026-11-17T10:00:00+09:00'),
  _reservation('w-sun', '2026-11-22T18:00:00+09:00'),
  _reservation(
    'w-cancelled',
    '2026-11-21T10:00:00+09:00',
    status: ReservationStatus.cancelled,
  ),
  _reservation('prev-sun', '2026-11-15T18:00:00+09:00'),
  _reservation('next-mon', '2026-11-23T10:00:00+09:00'),
];

/// 本日のこれからの予約の占有の記録（13:00、15:00〜16:30、18:00〜19:00）。
///
/// 12:40 から見た空きの予約枠は、13:00〜18:30 の 12 枠のうち、占有の 6 枠を除いた 6 枠。
List<OccupiedSlot> _sampleSlots() => [
  for (final (id, time) in [
    ('t-1300', '13:00'),
    ('t-1500', '15:00'),
    ('t-1500', '15:30'),
    ('t-1500', '16:00'),
    ('t-1800', '18:00'),
    ('t-1800', '18:30'),
  ])
    OccupiedSlot(
      startAt: DateTime.parse('2026-11-20T$time:00+09:00'),
      reservationId: id,
    ),
];

/// スタッフでログインして、管理者のホーム（スタッフの最初の画面）を開く。
Future<AppHarness> _openStaffHome(
  WidgetTester tester, {
  FakeReservationRepository? reservations,
  FakeAvailabilityRepository? availability,
  FakeStoreSettingsRepository? storeSettings,
  Size size = const Size(390, 1400),
  double textScale = 1,
}) async {
  final app = await AppHarness.pump(
    tester,
    storeSettings: storeSettings,
    size: size,
    textScale: textScale,
    auth: FakeAuthRepository(signedInUser: _staff),
    reservations:
        reservations ??
        FakeReservationRepository(reservations: _sampleReservations()),
    availability:
        availability ?? FakeAvailabilityRepository(slots: _sampleSlots()),
    now: _now,
  );
  expect(app.location, AppRoutes.staffHome);
  return app;
}

/// 数の欄 [key] の読み上げ（「本日の予約 5件」など）。
String? _statLabel(WidgetTester tester, Key key) =>
    tester.getSemantics(find.byKey(key)).label;

/// 本日のスケジュールに出ている予約の ID の、上から順の並び。
List<String> _rowOrder(WidgetTester tester) {
  final shown = [
    for (final reservation in _sampleReservations())
      if (find.byKey(StaffHomeKeys.row(reservation.id)).evaluate().isNotEmpty)
        reservation.id,
  ];
  return shown..sort(
    (a, b) => tester
        .getTopLeft(find.byKey(StaffHomeKeys.row(a)))
        .dy
        .compareTo(tester.getTopLeft(find.byKey(StaffHomeKeys.row(b))).dy),
  );
}

ReservationDisplayStatus _statusOf(WidgetTester tester, String id) => tester
    .widget<ReservationDisplayStatusBadge>(find.byKey(StaffHomeKeys.status(id)))
    .status;

void main() {
  testWidgets('上部バーは「管理者メニュー」と「管理者」の印で、下部タブは「ホーム」を選んでいる', (
    tester,
  ) async {
    await _openStaffHome(tester);

    final bar = find.byType(AppTopBar);
    expect(
      find.descendant(of: bar, matching: find.text('管理者メニュー')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bar, matching: find.text('管理者')),
      findsOneWidget,
    );
    expect(find.byKey(AppPageKeys.of(AppRoutes.staffHome)), findsOneWidget);
    expect(tester.widget<AppTabBar>(find.byType(AppTabBar)).selectedIndex, 0);
  });

  testWidgets('本日の日付と、本日・今週の予約の件数、本日の空きの枠数を出す（#87 要件 28・29）', (
    tester,
  ) async {
    await _openStaffHome(tester);

    expect(find.text('本日'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(StaffHomeKeys.date)).data,
      '11月20日（金）',
    );
    // 本日はキャンセル済みを除く 5 件、今週は前の週の日曜・次の週の月曜を除く 7 件。
    expect(_statLabel(tester, StaffHomeKeys.todayCount), '本日の予約 5件');
    expect(_statLabel(tester, StaffHomeKeys.weekCount), '今週の予約 7件');
    expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き 6枠');
  });

  testWidgets('本日のスケジュールは、本日の予約済みの予約を開始時刻の順に出し、キャンセル済みは出さない', (
    tester,
  ) async {
    await _openStaffHome(tester);

    expect(find.text('本日のスケジュール'), findsOneWidget);
    expect(_rowOrder(tester), [
      't-1000',
      't-1130',
      't-1300',
      't-1500',
      't-1800',
    ]);
    expect(_statusOf(tester, 't-1000'), ReservationDisplayStatus.visited);
    expect(_statusOf(tester, 't-1130'), ReservationDisplayStatus.visited);
    expect(_statusOf(tester, 't-1300'), ReservationDisplayStatus.upcoming);
    expect(find.text('佐藤 健 様'), findsOneWidget);
    expect(find.text('骨盤調整コース 45分'), findsOneWidget);
    expect(find.text('〜12:15'), findsOneWidget);
    // スタッフの予約一覧と違い、ここでは「キャンセル」を置かない。
    expect(find.text('キャンセル'), findsNothing);
  });

  testWidgets('本日の予約がないときは「本日の予約はありません」を出し、件数は 0', (tester) async {
    await _openStaffHome(
      tester,
      reservations: FakeReservationRepository(
        reservations: [_reservation('w-tue', '2026-11-17T10:00:00+09:00')],
      ),
      availability: FakeAvailabilityRepository(),
    );

    expect(find.byKey(StaffHomeKeys.empty), findsOneWidget);
    expect(find.text('本日の予約はありません'), findsOneWidget);
    expect(_statLabel(tester, StaffHomeKeys.todayCount), '本日の予約 0件');
    expect(_statLabel(tester, StaffHomeKeys.weekCount), '今週の予約 1件');
    // 12:40 から見て、13:00〜18:30 の 12 枠が空き。
    expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き 12枠');
  });

  testWidgets('予約枠の間隔が 60 分なら、本日の空きの枠数を 1 時間おきの予約枠で数える（#112 要件 18）', (
    tester,
  ) async {
    // 12:40 から見て、13:00〜18:00 の 6 枠のうち、占有の記録がある 13:00・15:00・
    // 16:00・18:00 を除いた 14:00・17:00 の 2 枠。
    await _openStaffHome(
      tester,
      storeSettings: FakeStoreSettingsRepository(
        rules: BookingRules.defaults.copyWith(slotIntervalMinutes: 60),
      ),
    );

    expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き 2枠');
  });

  group('当日予約を受け付けるとき（#112 要件 18・20）', () {
    testWidgets('締切を過ぎた予約枠は、本日の空きの枠数に数えない', (tester) async {
      // 開始3時間前で今が 12:40 なら、15:40 より後（16:00 から）だけ。16:00〜18:30 の
      // 6 枠のうち、16:00 と 18:00・18:30 が埋まっているので 3 枠。
      await _openStaffHome(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          rules: BookingRules.defaults.copyWith(sameDayCutoffHours: 3),
        ),
      );

      expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き 3枠');
    });

    testWidgets('開いたまま締切の時刻を過ぎると、その予約枠を数えなくなる', (tester) async {
      // 開始3時間前で今が 12:40 なら、16:30・17:00・17:30 の 3 枠。13:30 に 16:30 の
      // 締切が来て、2 枠になる。
      final app = await _openStaffHome(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          rules: BookingRules.defaults.copyWith(sameDayCutoffHours: 3),
        ),
      );
      expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き 3枠');

      app.clock.current = DateTime.parse('2026-11-20T13:30:00+09:00');
      await tester.pump(const Duration(minutes: 50));
      await tester.pumpAndSettle();

      expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き 2枠');
    });

    testWidgets('設定を読めないときは、既定の値で数えず「-」と再試行を出し、再試行で読み直す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(
        rules: BookingRules.defaults.copyWith(sameDayCutoffHours: 3),
      );
      storeSettings.bookingRules.error = Exception('unavailable');
      final app = await _openStaffHome(tester, storeSettings: storeSettings);

      expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き -');
      expect(find.text('空きの枠数を読み込めませんでした'), findsOneWidget);

      storeSettings.bookingRules.error = null;
      await app.tap(StaffHomeKeys.statsRetry);

      expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き 3枠');
    });
  });

  testWidgets('「予約一覧」でスタッフの予約一覧に進む', (tester) async {
    final app = await _openStaffHome(tester);

    await app.tap(StaffHomeKeys.reservationsLink);

    expect(app.location, AppRoutes.staffReservations);
  });

  testWidgets('管理メニューの「営業時間・予約枠」「メニューを登録」で、それぞれの画面に進む', (
    tester,
  ) async {
    final app = await _openStaffHome(tester);
    expect(find.text('管理メニュー'), findsOneWidget);

    await app.tap(StaffHomeKeys.scheduleMenu);
    expect(app.location, AppRoutes.staffSchedule);

    await app.tap(AppTabKeys.staffHome);
    await app.tap(StaffHomeKeys.menusMenu);
    expect(app.location, AppRoutes.staffMenus);
  });

  testWidgets('「利用者画面に戻る」「お店情報の編集」「お知らせを配信」は出さない（#87 要件 14 と表）', (
    tester,
  ) async {
    await _openStaffHome(tester);

    for (final text in ['利用者画面に戻る', 'お店情報の編集', 'お知らせを配信', '初回']) {
      expect(find.text(text), findsNothing, reason: text);
      expect(find.bySemanticsLabel(text), findsNothing, reason: text);
      expect(find.byTooltip(text), findsNothing, reason: text);
    }
  });

  group('ログアウト（#87 要件 14・32）', () {
    testWidgets('右上のログアウトで確認を出し、「ログアウト」でようこそに戻る', (tester) async {
      final app = await _openStaffHome(tester);
      expect(find.byTooltip('ログアウト'), findsOneWidget);

      await app.tap(StaffHomeKeys.logout);
      expect(find.text('次回はメールアドレスとパスワードでログインします。'), findsOneWidget);
      await app.tap(LogoutDialog.confirmKey);

      expect(app.auth.calls, contains('signOut'));
      expect(app.location, AppRoutes.welcome);
    });

    testWidgets('確認で「戻る」を選ぶと、ログアウトしない', (tester) async {
      final app = await _openStaffHome(tester);

      await app.tap(StaffHomeKeys.logout);
      await app.tap(LogoutDialog.cancelKey);

      expect(find.byType(LogoutDialog), findsNothing);
      expect(app.auth.calls, isNot(contains('signOut')));
      expect(app.location, AppRoutes.staffHome);
    });

    testWidgets('確認が出る前に続けて押しても、確認は 1 つだけ出る', (tester) async {
      await _openStaffHome(tester);

      await tester.tap(find.byKey(StaffHomeKeys.logout));
      await tester.tap(find.byKey(StaffHomeKeys.logout));
      await tester.pumpAndSettle();

      expect(find.byType(LogoutDialog), findsOneWidget);
    });
  });

  group('読み込み', () {
    testWidgets('予約を読み込めないときは、スケジュールの場所に失敗と再試行を出し、件数は「-」', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      final app = await _openStaffHome(tester, reservations: reservations);

      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      expect(_statLabel(tester, StaffHomeKeys.todayCount), '本日の予約 -');
      expect(_statLabel(tester, StaffHomeKeys.weekCount), '今週の予約 -');
      // 空きの枠数は、予約とは別に読むので出す。
      expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き 6枠');
      // 失敗と再試行は、スケジュールの場所の 1 か所だけに出す。
      expect(find.byKey(StaffHomeKeys.statsRetry), findsNothing);
      expect(find.text('今週の予約の件数を読み込めませんでした'), findsNothing);

      reservations.watched.error = null;
      await app.tap(AsyncSectionKeys.retry);

      expect(find.byKey(AsyncSectionKeys.failed), findsNothing);
      expect(_statLabel(tester, StaffHomeKeys.todayCount), '本日の予約 5件');
      expect(_statLabel(tester, StaffHomeKeys.weekCount), '今週の予約 7件');
      expect(find.byKey(StaffHomeKeys.row('t-1300')), findsOneWidget);
    });

    testWidgets('空きの枠数を読み込めないときは「-」とその旨・再試行を出し、件数とスケジュールは出す', (
      tester,
    ) async {
      final availability = FakeAvailabilityRepository(slots: _sampleSlots());
      availability.occupied.error = Exception('unavailable');
      final app = await _openStaffHome(tester, availability: availability);

      expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き -');
      expect(find.text('空きの枠数を読み込めませんでした'), findsOneWidget);
      expect(_statLabel(tester, StaffHomeKeys.todayCount), '本日の予約 5件');
      expect(find.byKey(StaffHomeKeys.row('t-1300')), findsOneWidget);

      availability.occupied.error = null;
      await app.tap(StaffHomeKeys.statsRetry);

      expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き 6枠');
      expect(find.text('空きの枠数を読み込めませんでした'), findsNothing);
    });

    testWidgets('本日のほかの日の予約だけ読めないときは、本日の件数とスケジュールを出し、今週の件数は「-」と再試行', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..failingDates.add(const JstDate(2026, 11, 19));
      final app = await _openStaffHome(tester, reservations: reservations);

      expect(_statLabel(tester, StaffHomeKeys.todayCount), '本日の予約 5件');
      expect(_statLabel(tester, StaffHomeKeys.weekCount), '今週の予約 -');
      expect(find.byKey(StaffHomeKeys.row('t-1300')), findsOneWidget);
      expect(find.byKey(AsyncSectionKeys.failed), findsNothing);
      expect(find.text('今週の予約の件数を読み込めませんでした'), findsOneWidget);

      reservations.failingDates.clear();
      await app.tap(StaffHomeKeys.statsRetry);

      expect(_statLabel(tester, StaffHomeKeys.weekCount), '今週の予約 7件');
      expect(find.text('今週の予約の件数を読み込めませんでした'), findsNothing);
    });

    testWidgets('予約も空きの枠数も読めないときは、失敗と再試行をスケジュールの場所の 1 か所だけに出す', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      final availability = FakeAvailabilityRepository(slots: _sampleSlots());
      availability.occupied.error = Exception('unavailable');
      final app = await _openStaffHome(
        tester,
        reservations: reservations,
        availability: availability,
      );

      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      expect(find.text('再試行'), findsOneWidget);
      expect(find.text('空きの枠数を読み込めませんでした'), findsNothing);
      expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き -');

      // 1 回の再試行で、予約と空きの枠数の両方を読み直す。
      reservations.watched.error = null;
      availability.occupied.error = null;
      await app.tap(AsyncSectionKeys.retry);

      expect(_statLabel(tester, StaffHomeKeys.todayCount), '本日の予約 5件');
      expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き 6枠');
    });

    testWidgets('読み込み中は、件数を「-」にして、スケジュールの場所に進行表示を出す', (tester) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.hold = true;
      final availability = FakeAvailabilityRepository(slots: _sampleSlots());
      availability.occupied.hold = true;
      await AppHarness.pump(
        tester,
        size: const Size(390, 1400),
        auth: FakeAuthRepository(signedInUser: _staff),
        reservations: reservations,
        availability: availability,
        now: _now,
        settle: false,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
      expect(_statLabel(tester, StaffHomeKeys.todayCount), '本日の予約 -');
      expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き -');
    });
  });

  testWidgets('開いたまま予約の開始時刻を過ぎると、来店済みにし、空きの枠数も減らす', (tester) async {
    final app = await _openStaffHome(tester);
    expect(_statusOf(tester, 't-1300'), ReservationDisplayStatus.upcoming);

    // 13:00 の予約の開始時刻と、13:00 の予約枠（占有されている）を過ぎる。
    // 13:30 の空きの予約枠はまだ空き。
    app.clock.current = DateTime.parse('2026-11-20T13:00:00+09:00');
    await tester.pump(const Duration(minutes: 20));
    await tester.pumpAndSettle();

    expect(_statusOf(tester, 't-1300'), ReservationDisplayStatus.visited);
    expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き 6枠');

    app.clock.current = DateTime.parse('2026-11-20T13:30:00+09:00');
    await tester.pump(const Duration(minutes: 30));
    await tester.pumpAndSettle();

    expect(_statLabel(tester, StaffHomeKeys.openSlots), '本日の空き 5枠');
  });

  testWidgets('開いたまま日本時間の 0:00 を過ぎると、日付と件数を次の日で求め直す', (tester) async {
    final app = await _openStaffHome(tester);

    app.clock.current = DateTime.parse('2026-11-21T00:00:00+09:00');
    await tester.pump(const Duration(hours: 12));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(StaffHomeKeys.date)).data,
      '11月21日（土）',
    );
    // 21 日はキャンセル済みの 1 件だけ。今週は同じ週なので 7 件のまま。
    expect(_statLabel(tester, StaffHomeKeys.todayCount), '本日の予約 0件');
    expect(_statLabel(tester, StaffHomeKeys.weekCount), '今週の予約 7件');
  });

  testWidgets('文字の大きさ 2.0 でも、はみ出さない', (tester) async {
    await _openStaffHome(tester, size: const Size(320, 2400), textScale: 2);

    expect(tester.takeException(), isNull);
    expect(_statLabel(tester, StaffHomeKeys.weekCount), '今週の予約 7件');
  });
}
