import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_tab_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_display_status.dart';
import 'package:reservation_app/features/reservation/presentation/cancel_reservation_dialog.dart';
import 'package:reservation_app/features/staff_reservation/presentation/staff_reservations_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_availability_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/session_expired.dart';

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

/// 日本時間 2026-11-12（木）14:00。その週は 11-09（月、定休日）〜11-15（日）。
final DateTime _now = DateTime.parse('2026-11-12T14:00:00+09:00');

const _today = JstDate(2026, 11, 12);

Reservation _reservation(
  String id,
  String startAt, {
  String menuName = '全身整体コース',
  int durationMinutes = 60,
  String customerName = '山田 花子',
  ReservationStatus status = ReservationStatus.booked,
  CancelledBy? cancelledBy,
}) => Reservation(
  id: id,
  menuName: menuName,
  durationMinutes: durationMinutes,
  priceYen: 6000,
  startAt: DateTime.parse(startAt),
  status: status,
  customerName: customerName,
  cancelledBy: cancelledBy,
);

/// 今日の 4 件（登録の順は開始時刻の順にしない）と、前後の日の予約。
///
/// 今（14:00）から見て、10:00 は来店済み、13:00 はキャンセル済み、15:00・18:00 は
/// これからの予約（予約確定）。
List<Reservation> _sampleReservations() => [
  _reservation(
    'evening',
    '2026-11-12T18:00:00+09:00',
    menuName: '肩・首集中ケア',
    durationMinutes: 30,
    customerName: '鈴木 一郎',
  ),
  _reservation('morning', '2026-11-12T10:00:00+09:00'),
  _reservation(
    'cancelled',
    '2026-11-12T13:00:00+09:00',
    durationMinutes: 90,
    customerName: '佐藤 健',
    status: ReservationStatus.cancelled,
    cancelledBy: CancelledBy.customer,
  ),
  _reservation(
    'afternoon',
    '2026-11-12T15:00:00+09:00',
    menuName: '肩・首集中ケア',
    durationMinutes: 30,
    customerName: 'ゲスト-A1B2',
  ),
  _reservation(
    'tomorrow',
    '2026-11-13T11:00:00+09:00',
    customerName: '田中 次郎',
  ),
  _reservation(
    'yesterday',
    '2026-11-11T16:00:00+09:00',
    customerName: '高橋 三郎',
    status: ReservationStatus.cancelled,
    cancelledBy: CancelledBy.staff,
  ),
];

/// 今日のこれからの予約（15:00・18:00 の 30 分）の占有の記録。
List<OccupiedSlot> _sampleSlots() => [
  OccupiedSlot(
    startAt: DateTime.parse('2026-11-12T15:00:00+09:00'),
    reservationId: 'afternoon',
  ),
  OccupiedSlot(
    startAt: DateTime.parse('2026-11-12T18:00:00+09:00'),
    reservationId: 'evening',
  ),
];

/// スタッフでログインして、スタッフの予約一覧を開く。
Future<AppHarness> _openStaffReservations(
  WidgetTester tester, {
  FakeReservationRepository? reservations,
  FakeAvailabilityRepository? availability,
  FakeStoreSettingsRepository? storeSettings,
  DateTime? now,
  bool settle = true,
  Size size = const Size(390, 1400),
  double textScale = 1,
}) async {
  final app = await AppHarness.pump(
    tester,
    size: size,
    textScale: textScale,
    auth: FakeAuthRepository(signedInUser: _staff),
    reservations:
        reservations ??
        FakeReservationRepository(reservations: _sampleReservations()),
    availability:
        availability ?? FakeAvailabilityRepository(slots: _sampleSlots()),
    storeSettings: storeSettings,
    now: now ?? _now,
    // スタッフのログイン後の最初の画面がこの一覧なので、読み込み中のままのときは、
    // 起動でも落ち着くまで待たない。
    settle: settle,
  );
  app.router.go(AppRoutes.staffReservations);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
  return app;
}

Finder _textIn(Key key, String text) =>
    find.descendant(of: find.byKey(key), matching: find.text(text));

/// 出ている予約の行の ID の、上から順の並び。
List<String> _rowOrder(WidgetTester tester, List<String> candidates) {
  final shown = [
    for (final id in candidates)
      if (find.byKey(StaffReservationsKeys.row(id)).evaluate().isNotEmpty) id,
  ];
  return shown..sort(
    (a, b) => tester
        .getTopLeft(find.byKey(StaffReservationsKeys.row(a)))
        .dy
        .compareTo(
          tester.getTopLeft(find.byKey(StaffReservationsKeys.row(b))).dy,
        ),
  );
}

/// 週の日付の切り替えの [date] の札に出ている文字。
List<String> _dayTexts(WidgetTester tester, JstDate date) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(
      of: find.byKey(StaffReservationsKeys.day(date)),
      matching: find.byType(Text),
    ),
  ))
    text.data!,
];

/// 週の日付の切り替えの [date] の札の地の色と枠線の色。
(Color?, Color) _dayColors(WidgetTester tester, JstDate date) {
  final material = tester.widget<Material>(
    find
        .descendant(
          of: find.byKey(StaffReservationsKeys.day(date)),
          matching: find.byType(Material),
        )
        .first,
  );
  final shape = material.shape! as RoundedRectangleBorder;
  return (material.color, shape.side.color);
}

/// 選んでいる日（週の日付の切り替えで primary の地の札）。
JstDate? _selectedDay(WidgetTester tester, List<JstDate> week) {
  for (final date in week) {
    if (_dayColors(tester, date).$1 == AppColors.primary) return date;
  }
  return null;
}

/// 選んだ日の件数と空きの枠数に出ている文字。
String _summary(WidgetTester tester) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.byKey(StaffReservationsKeys.summary),
        matching: find.byType(Text),
      ),
    )
    .map((text) => text.data)
    .join('／');

/// [id] の予約の「キャンセル」が押せるか。
bool _cancelEnabled(WidgetTester tester, String id) =>
    tester
        .widget<OutlinedButton>(find.byKey(StaffReservationsKeys.cancel(id)))
        .onPressed !=
    null;

List<JstDate> _weekOf(JstDate monday) => [
  for (var i = 0; i < 7; i++) monday.addDays(i),
];

final List<JstDate> _thisWeek = _weekOf(const JstDate(2026, 11, 9));

const _allIds = [
  'morning',
  'cancelled',
  'afternoon',
  'evening',
  'tomorrow',
  'yesterday',
];

void main() {
  group('表示', () {
    testWidgets('最初に開いたとき、上部のバーに「予約管理」と「管理者」が出て、今日の予約が開始時刻の順に出る', (
      tester,
    ) async {
      await _openStaffReservations(tester);

      final topBar = find.byType(AppTopBar);
      expect(
        find.descendant(of: topBar, matching: find.text('予約管理')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: topBar, matching: find.text('管理者')),
        findsOneWidget,
      );
      expect(_rowOrder(tester, _allIds), [
        'morning',
        'cancelled',
        'afternoon',
        'evening',
      ]);
    });

    testWidgets('各行に開始時刻と終了時刻・お名前（様）・メニューと所要時間・状態の印が出る', (tester) async {
      await _openStaffReservations(tester);

      final row = StaffReservationsKeys.row('afternoon');
      expect(_textIn(row, '15:00'), findsOneWidget);
      expect(_textIn(row, '〜15:30'), findsOneWidget);
      expect(_textIn(row, 'ゲスト-A1B2 様'), findsOneWidget);
      expect(_textIn(row, '肩・首集中ケア 30分'), findsOneWidget);
      expect(
        _textIn(StaffReservationsKeys.status('afternoon'), '予約確定'),
        findsOneWidget,
      );
    });

    testWidgets('状態の印は、今の時刻で「予約確定」「来店済み」「キャンセル」に分かれる（要件 22）', (
      tester,
    ) async {
      await _openStaffReservations(tester);

      for (final (id, label) in [
        ('morning', '来店済み'),
        ('cancelled', 'キャンセル'),
        ('afternoon', '予約確定'),
        ('evening', '予約確定'),
      ]) {
        expect(
          _textIn(StaffReservationsKeys.status(id), label),
          findsOneWidget,
          reason: id,
        );
      }
    });

    testWidgets('キャンセル済みの予約は、開始時刻とお名前に取り消し線を引く', (tester) async {
      await _openStaffReservations(tester);

      for (final text in ['13:00', '佐藤 健 様']) {
        final style = tester
            .widget<Text>(_textIn(StaffReservationsKeys.row('cancelled'), text))
            .style!;
        expect(style.decoration, TextDecoration.lineThrough, reason: text);
      }
      final upcoming = tester
          .widget<Text>(
            _textIn(StaffReservationsKeys.row('afternoon'), '15:00'),
          )
          .style!;
      expect(upcoming.decoration, isNot(TextDecoration.lineThrough));
    });

    testWidgets('キャンセル済みの予約には、誰がキャンセルしたか（お客様・管理者）を小さく出す', (
      tester,
    ) async {
      final app = await _openStaffReservations(tester);

      expect(
        _textIn(StaffReservationsKeys.row('cancelled'), 'お客様がキャンセル'),
        findsOneWidget,
      );
      expect(find.text('お客様がキャンセル'), findsOneWidget);
      expect(find.text('管理者がキャンセル'), findsNothing);

      await app.tap(StaffReservationsKeys.day(_thisWeek[2]));
      expect(
        _textIn(StaffReservationsKeys.row('yesterday'), '管理者がキャンセル'),
        findsOneWidget,
      );
    });

    testWidgets('誰がキャンセルしたか分からないキャンセル済みの予約には、その行を出さない', (tester) async {
      await _openStaffReservations(
        tester,
        reservations: FakeReservationRepository(
          reservations: [
            _reservation(
              'unknown',
              '2026-11-12T16:00:00+09:00',
              status: ReservationStatus.cancelled,
            ),
          ],
        ),
      );

      expect(find.textContaining('がキャンセル'), findsNothing);
    });

    testWidgets('スマホの幅（390）でも、状態の印は 1 行に収まる', (tester) async {
      await _openStaffReservations(tester);

      for (final (id, label) in [
        ('cancelled', 'キャンセル'),
        ('afternoon', '予約確定'),
        ('morning', '来店済み'),
      ]) {
        final text = _textIn(StaffReservationsKeys.status(id), label);
        final style = tester.widget<Text>(text).style!;
        // 折り返すと、文字の高さが 1 行ぶんの 2 倍近くになる。
        expect(
          tester.getSize(text).height,
          lessThan(style.fontSize! * 1.5),
          reason: '$id の印が折り返している',
        );
      }
    });

    testWidgets('お客さんのお名前がない予約は、お名前の行を出さない', (tester) async {
      await _openStaffReservations(
        tester,
        reservations: FakeReservationRepository(
          reservations: [
            _reservation(
              'unnamed',
              '2026-11-12T16:00:00+09:00',
              customerName: '',
            ),
          ],
        ),
      );

      expect(
        find.descendant(
          of: find.byKey(StaffReservationsKeys.row('unnamed')),
          matching: find.byType(Text),
        ),
        // 開始時刻・終了時刻・メニュー・状態の印・「キャンセル」。
        findsNWidgets(5),
      );
    });

    testWidgets('文字の大きさ 2.0 でも、スマホの画面（390×844）ではみ出さずに出せる', (tester) async {
      await _openStaffReservations(
        tester,
        size: const Size(390, 844),
        textScale: 2,
      );

      expect(tester.takeException(), isNull);
      await tester.ensureVisible(
        find.byKey(StaffReservationsKeys.cancel('evening')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('電話のボタン・予約の手動追加・受付の停止・週表示・初回の印は出ない（#87 の表）', (
      tester,
    ) async {
      await _openStaffReservations(tester);

      expect(find.text('この日の予約受付を停止する'), findsNothing);
      expect(find.text('週表示'), findsNothing);
      expect(find.text('初回'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('手動で追加|に電話')), findsNothing);
      expect(find.byTooltip('予約を手動で追加'), findsNothing);
      // 上部のバーの右は空けておく。
      expect(
        find.descendant(
          of: find.byType(AppTopBar),
          matching: find.byType(IconButton),
        ),
        findsNothing,
      );
    });
  });

  group('週の日付の切り替え', () {
    testWidgets('選んだ日を含む週の月曜〜日曜の 7 日が、曜日・日・件数で並ぶ', (tester) async {
      await _openStaffReservations(tester);

      expect(find.text('2026年11月'), findsOneWidget);
      expect(_dayTexts(tester, _thisWeek[0]), ['月', '9', '休']);
      expect(_dayTexts(tester, _thisWeek[1]), ['火', '10', '0件']);
      // キャンセル済みは数えない。
      expect(_dayTexts(tester, _thisWeek[2]), ['水', '11', '0件']);
      // 来店済みは数え、キャンセル済みは数えない（#87 要件 29）。
      expect(_dayTexts(tester, _thisWeek[3]), ['木', '12', '3件']);
      expect(_dayTexts(tester, _thisWeek[4]), ['金', '13', '1件']);
      expect(_dayTexts(tester, _thisWeek[5]), ['土', '14', '0件']);
      expect(_dayTexts(tester, _thisWeek[6]), ['日', '15', '0件']);
      final left = [
        for (final date in _thisWeek)
          tester.getTopLeft(find.byKey(StaffReservationsKeys.day(date))).dx,
      ];
      expect(left, orderedEquals([...left]..sort()));
    });

    testWidgets('件数を読み込めない日の札は、読み上げで日付だけを読む', (tester) async {
      final semantics = tester.ensureSemantics();
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      await _openStaffReservations(tester, reservations: reservations);

      expect(
        tester.getSemantics(
          find.byKey(StaffReservationsKeys.day(_thisWeek[4])),
        ),
        isSemantics(label: '11月13日（金）', isButton: true),
      );
      semantics.dispose();
    });

    testWidgets('幅 360 の端末でも、日付の札と絞り込みの札の押せる範囲は 44 以上', (
      tester,
    ) async {
      final app = await _openStaffReservations(
        tester,
        size: const Size(360, 1400),
      );

      for (final date in _thisWeek) {
        final size = tester.getSize(
          find.byKey(StaffReservationsKeys.day(date)),
        );
        expect(size.width, greaterThanOrEqualTo(44), reason: '$date');
        expect(size.height, greaterThanOrEqualTo(44), reason: '$date');
      }
      for (final status in [null, ...ReservationDisplayStatus.values]) {
        final key = StaffReservationsKeys.filter(status);
        expect(
          tester.getSize(find.byKey(key)).height,
          greaterThanOrEqualTo(44),
        );
        // 見た目の札は、デザイン案の高さ 40 のまま。
        final chip = find
            .descendant(of: find.byKey(key), matching: find.byType(Material))
            .first;
        expect(tester.getSize(chip).height, 40);
      }

      // 見た目の札は、本文の左右の余白（16）の内側にそろって並ぶ。
      Rect chipOf(JstDate date) => tester.getRect(
        find
            .descendant(
              of: find.byKey(StaffReservationsKeys.day(date)),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(chipOf(_thisWeek.first).left, 16);
      expect(chipOf(_thisWeek.last).right, closeTo(360 - 16, 0.01));
      expect(
        chipOf(_thisWeek[1]).left - chipOf(_thisWeek[0]).right,
        closeTo(8, 0.01),
      );

      // 札の見た目の外（札どうしの間）を押しても、その日を選べる。
      final friday = tester.getRect(
        find.byKey(StaffReservationsKeys.day(_thisWeek[4])),
      );
      await tester.tapAt(friday.centerLeft + const Offset(1, 0));
      await tester.pumpAndSettle();
      expect(_selectedDay(tester, _thisWeek), _thisWeek[4]);

      // 絞り込みの札の見た目の上（押せる余白）を押しても、その状態で絞り込める。
      final visited = tester.getRect(
        find.byKey(
          StaffReservationsKeys.filter(ReservationDisplayStatus.visited),
        ),
      );
      await app.tap(StaffReservationsKeys.day(_today));
      await tester.tapAt(visited.topCenter + const Offset(0, 1));
      await tester.pumpAndSettle();
      expect(_rowOrder(tester, _allIds), ['morning']);
    });

    testWidgets('読み上げでは、日付の札は日付と件数を読む押せるボタン', (tester) async {
      final semantics = tester.ensureSemantics();
      await _openStaffReservations(tester);

      expect(
        tester.getSemantics(
          find.byKey(StaffReservationsKeys.day(_thisWeek[4])),
        ),
        isSemantics(
          label: '11月13日（金）、1件',
          isButton: true,
          hasTapAction: true,
          isSelected: false,
        ),
      );
      expect(
        tester.getSemantics(find.byKey(StaffReservationsKeys.day(_today))),
        isSemantics(isButton: true, hasTapAction: true, isSelected: true),
      );
      semantics.dispose();
    });

    testWidgets('休業日は「休」を出し、お休みの日でも予約が入っていれば件数を出す', (tester) async {
      await _openStaffReservations(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {const JstDate(2026, 11, 14)},
        ),
        reservations: FakeReservationRepository(
          reservations: [
            // 定休日の月曜に、休みにする前から入っていた予約。
            _reservation('monday', '2026-11-09T11:00:00+09:00'),
          ],
        ),
      );

      expect(_dayTexts(tester, _thisWeek[5]), ['土', '14', '休']);
      expect(_dayTexts(tester, _thisWeek[0]), ['月', '9', '1件']);
    });

    testWidgets('今日の札は primary の地で選ばれていて、ほかの日を選ぶと今日は primary の枠線になる', (
      tester,
    ) async {
      final app = await _openStaffReservations(tester);

      expect(_selectedDay(tester, _thisWeek), _today);
      expect(_dayColors(tester, _thisWeek[4]), (
        AppColors.surface,
        AppColors.line,
      ));

      await app.tap(StaffReservationsKeys.day(_thisWeek[4]));

      expect(_selectedDay(tester, _thisWeek), _thisWeek[4]);
      expect(_dayColors(tester, _today), (
        AppColors.surface,
        AppColors.primary,
      ));
      expect(_rowOrder(tester, _allIds), ['tomorrow']);
    });

    testWidgets('前の週・次の週で 7 日ずつ動き、年月と並ぶ 7 日が替わる', (tester) async {
      final app = await _openStaffReservations(tester);

      await app.tap(StaffReservationsKeys.nextWeek);

      final nextWeek = _weekOf(const JstDate(2026, 11, 16));
      expect(_selectedDay(tester, nextWeek), const JstDate(2026, 11, 19));
      expect(find.byKey(StaffReservationsKeys.day(_today)), findsNothing);
      expect(find.byKey(StaffReservationsKeys.empty), findsOneWidget);

      // 月をまたぐ週では、選んでいる日の年月を出す。
      await app.tap(StaffReservationsKeys.nextWeek);
      await app.tap(StaffReservationsKeys.nextWeek);
      expect(
        _selectedDay(tester, _weekOf(const JstDate(2026, 11, 30))),
        const JstDate(2026, 12, 3),
      );
      expect(find.text('2026年12月'), findsOneWidget);

      for (var i = 0; i < 4; i++) {
        await app.tap(StaffReservationsKeys.previousWeek);
      }
      final lastWeek = _weekOf(const JstDate(2026, 11, 2));
      expect(_selectedDay(tester, lastWeek), const JstDate(2026, 11, 5));
      expect(find.byTooltip('前の週'), findsOneWidget);
      expect(find.byTooltip('次の週'), findsOneWidget);
    });

    testWidgets('「日付を選ぶ」で日付を選べ、選んだ日の予約が出る', (tester) async {
      final app = await _openStaffReservations(tester);

      expect(_textIn(StaffReservationsKeys.date, '日付を選ぶ'), findsOneWidget);
      await app.tap(StaffReservationsKeys.date);
      final dialog = find.byType(DatePickerDialog);
      expect(dialog, findsOneWidget);
      await tester.tap(
        find.descendant(of: dialog, matching: find.text('13')),
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(_selectedDay(tester, _thisWeek), const JstDate(2026, 11, 13));
      expect(_rowOrder(tester, _allIds), ['tomorrow']);
    });

    testWidgets('カレンダーの「今日」は、端末の今日ではなく、時計の日本時間の今日', (tester) async {
      // 端末の時計（DateTime.now()）とは別の日にする。
      final app = await _openStaffReservations(
        tester,
        now: DateTime.parse('2030-01-15T10:00:00+09:00'),
      );

      await app.tap(StaffReservationsKeys.date);

      final dialog = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(dialog.currentDate, DateTime(2030, 1, 15));
    });

    testWidgets('日本時間の 0:30 に開くと、日本時間の今日（UTC では前の日）を選んでいる', (
      tester,
    ) async {
      await _openStaffReservations(
        tester,
        now: DateTime.parse('2026-11-12T00:30:00+09:00'),
      );

      expect(_selectedDay(tester, _thisWeek), _today);
      expect(_rowOrder(tester, _allIds), [
        'morning',
        'cancelled',
        'afternoon',
        'evening',
      ]);
    });

    testWidgets('別のタブから戻ると、また今日から始まる', (tester) async {
      final app = await _openStaffReservations(tester);
      await app.tap(StaffReservationsKeys.nextWeek);

      await app.tap(AppTabKeys.staffSchedule);
      await app.tap(AppTabKeys.staffReservations);

      expect(_selectedDay(tester, _thisWeek), _today);
    });

    testWidgets('開いたまま日本時間の 0:00 を過ぎると、今日の枠線が次の日に移る（選んだ日はそのまま）', (
      tester,
    ) async {
      final app = await _openStaffReservations(tester);

      app.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
      await tester.pump(const Duration(hours: 10));
      await tester.pumpAndSettle();

      expect(_selectedDay(tester, _thisWeek), _today);
      expect(
        _dayColors(tester, _thisWeek[4]),
        (AppColors.surface, AppColors.primary),
      );
    });
  });

  group('状態での絞り込み', () {
    testWidgets('札に「すべて」と各状態の件数が出て、最初は「すべて」を選んでいる', (tester) async {
      await _openStaffReservations(tester);

      for (final (status, label) in [
        (null, 'すべて 4'),
        (ReservationDisplayStatus.upcoming, '予約確定 2'),
        (ReservationDisplayStatus.visited, '来店済み 1'),
        (ReservationDisplayStatus.cancelled, 'キャンセル 1'),
      ]) {
        expect(
          _textIn(StaffReservationsKeys.filter(status), label),
          findsOneWidget,
        );
      }
      final all = tester.widget<Material>(
        find
            .descendant(
              of: find.byKey(StaffReservationsKeys.filter(null)),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(all.color, AppColors.ink);
    });

    testWidgets('札を選ぶと、その状態の予約のカードだけが出て、「すべて」で元に戻る', (tester) async {
      final app = await _openStaffReservations(tester);

      await app.tap(
        StaffReservationsKeys.filter(ReservationDisplayStatus.visited),
      );
      expect(_rowOrder(tester, _allIds), ['morning']);

      await app.tap(
        StaffReservationsKeys.filter(ReservationDisplayStatus.upcoming),
      );
      expect(_rowOrder(tester, _allIds), ['afternoon', 'evening']);

      await app.tap(
        StaffReservationsKeys.filter(ReservationDisplayStatus.cancelled),
      );
      expect(_rowOrder(tester, _allIds), ['cancelled']);

      await app.tap(StaffReservationsKeys.filter(null));
      expect(_rowOrder(tester, _allIds), [
        'morning',
        'cancelled',
        'afternoon',
        'evening',
      ]);
    });

    testWidgets('開いたまま開始時刻を過ぎると、その予約は「予約確定」から「来店済み」に移る', (tester) async {
      final app = await _openStaffReservations(tester);
      await app.tap(
        StaffReservationsKeys.filter(ReservationDisplayStatus.visited),
      );
      expect(_rowOrder(tester, _allIds), ['morning']);

      // 今日 15:00 の予約の開始時刻になる。
      app.clock.current = DateTime.parse('2026-11-12T15:00:00+09:00');
      await tester.pump(const Duration(hours: 1));
      await tester.pumpAndSettle();

      expect(_rowOrder(tester, _allIds), ['morning', 'afternoon']);
      expect(
        _textIn(
          StaffReservationsKeys.filter(ReservationDisplayStatus.visited),
          '来店済み 2',
        ),
        findsOneWidget,
      );
      expect(
        _textIn(
          StaffReservationsKeys.filter(ReservationDisplayStatus.upcoming),
          '予約確定 1',
        ),
        findsOneWidget,
      );
    });

    testWidgets('絞り込んだ状態の予約がないときは「この日の「…」の予約はありません」が出る', (tester) async {
      final app = await _openStaffReservations(tester);
      await app.tap(
        StaffReservationsKeys.filter(ReservationDisplayStatus.visited),
      );

      // 明日の予約は、まだ来店済みにならない。
      await app.tap(StaffReservationsKeys.day(_thisWeek[4]));

      expect(find.byKey(StaffReservationsKeys.list), findsNothing);
      expect(find.text('この日の「来店済み」の予約はありません'), findsOneWidget);
    });
  });

  group('件数と空きの枠数', () {
    testWidgets('今日は、予約済みの件数と、今より後で占有の記録がない予約枠の数が出る', (tester) async {
      await _openStaffReservations(tester);

      // 14:30〜18:30 の 9 枠のうち、15:00・18:00 は占有の記録がある。
      expect(_summary(tester), '11月12日（木）予約 3件・空き 7枠');
    });

    testWidgets('今日より後の日は営業時間内の空いた予約枠をすべて、今日より前の日は 0 を出す', (
      tester,
    ) async {
      final app = await _openStaffReservations(tester);

      await app.tap(StaffReservationsKeys.day(_thisWeek[4]));
      // 10:00〜18:30 の 18 枠（明日の占有の記録はない）。
      expect(_summary(tester), '11月13日（金）予約 1件・空き 18枠');

      await app.tap(StaffReservationsKeys.day(_thisWeek[2]));
      expect(_summary(tester), '11月11日（水）予約 0件・空き 0枠');
    });

    testWidgets('定休日・休業日は空き 0 枠', (tester) async {
      final app = await _openStaffReservations(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {const JstDate(2026, 11, 14)},
        ),
      );

      await app.tap(StaffReservationsKeys.day(_thisWeek[5]));
      expect(_summary(tester), '11月14日（土）予約 0件・空き 0枠');

      await app.tap(StaffReservationsKeys.nextWeek);
      await app.tap(StaffReservationsKeys.day(const JstDate(2026, 11, 16)));
      expect(_summary(tester), '11月16日（月）予約 0件・空き 0枠');
    });

    testWidgets('開いたまま空きの予約枠の開始時刻を過ぎると、空きの枠数が減る', (tester) async {
      final app = await _openStaffReservations(tester);
      expect(_summary(tester), '11月12日（木）予約 3件・空き 7枠');

      app.clock.current = DateTime.parse('2026-11-12T14:30:00+09:00');
      await tester.pump(const Duration(minutes: 30));
      await tester.pumpAndSettle();

      expect(_summary(tester), '11月12日（木）予約 3件・空き 6枠');
    });

    testWidgets('空きの枠数を読み込めないときは、件数とカードを出したまま、その旨と「再試行」を出す', (
      tester,
    ) async {
      final availability = FakeAvailabilityRepository(slots: _sampleSlots());
      availability.occupied.error = Exception('unavailable');
      final app = await _openStaffReservations(
        tester,
        availability: availability,
      );

      expect(
        _summary(tester),
        '11月12日（木）予約 3件／空きの枠数を読み込めませんでした／再試行',
      );
      expect(find.byKey(StaffReservationsKeys.list), findsOneWidget);

      availability.occupied.error = null;
      await app.tap(StaffReservationsKeys.slotsRetry);

      expect(_summary(tester), '11月12日（木）予約 3件・空き 7枠');
    });
  });

  group('読み込み', () {
    testWidgets('その日に予約がないとき「この日の予約はありません」が出る', (tester) async {
      final app = await _openStaffReservations(tester);

      await app.tap(StaffReservationsKeys.day(_thisWeek[5]));

      expect(find.byKey(StaffReservationsKeys.empty), findsOneWidget);
      expect(find.text('この日の予約はありません'), findsOneWidget);
      expect(find.byKey(StaffReservationsKeys.list), findsNothing);
    });

    testWidgets('読み込み中は進行表示を出し、週の日付の切り替えは出したまま', (tester) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.hold = true;
      await _openStaffReservations(
        tester,
        reservations: reservations,
        settle: false,
      );

      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
      expect(find.byKey(StaffReservationsKeys.list), findsNothing);
      expect(find.byKey(StaffReservationsKeys.day(_today)), findsOneWidget);
      expect(find.byKey(StaffReservationsKeys.date), findsOneWidget);

      reservations.watched.release();
      await tester.pumpAndSettle();

      expect(find.byKey(AsyncSectionKeys.loading), findsNothing);
      expect(find.byKey(StaffReservationsKeys.list), findsOneWidget);
    });

    testWidgets('読み込みに失敗すると「読み込めませんでした」と「再試行」が出て、再試行で読み直す', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      final app = await _openStaffReservations(
        tester,
        reservations: reservations,
      );

      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      expect(find.text('読み込めませんでした'), findsOneWidget);
      expect(find.byKey(StaffReservationsKeys.list), findsNothing);

      expect(_dayTexts(tester, _thisWeek[4]), ['金', '13', '']);

      reservations.watched.error = null;
      await app.tap(AsyncSectionKeys.retry);

      expect(find.byKey(AsyncSectionKeys.failed), findsNothing);
      expect(find.byKey(StaffReservationsKeys.list), findsOneWidget);
      // 週のほかの日の件数も読み直す。
      expect(_dayTexts(tester, _thisWeek[4]), ['金', '13', '1件']);
    });

    testWidgets('予約と空きの枠数の両方を読めなかったときは、予約の「再試行」で両方を読み直す', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      final availability = FakeAvailabilityRepository(slots: _sampleSlots());
      availability.occupied.error = Exception('unavailable');
      final app = await _openStaffReservations(
        tester,
        reservations: reservations,
        availability: availability,
      );
      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);

      reservations.watched.error = null;
      availability.occupied.error = null;
      await app.tap(AsyncSectionKeys.retry);

      expect(_summary(tester), '11月12日（木）予約 3件・空き 7枠');
    });

    testWidgets('選んだ週の 7 日の予約を、日ごとに読む', (tester) async {
      final app = await _openStaffReservations(tester);

      expect(app.reservations.watchedDates.toSet(), _thisWeek.toSet());
    });
  });

  group('キャンセルを出す予約', () {
    testWidgets('これからの予約済みの予約には当日でも「キャンセル」が出て、来店済みとキャンセル済みには出ない', (
      tester,
    ) async {
      await _openStaffReservations(tester);

      expect(
        find.byKey(StaffReservationsKeys.cancel('afternoon')),
        findsOneWidget,
      );
      expect(
        find.byKey(StaffReservationsKeys.cancel('evening')),
        findsOneWidget,
      );
      expect(find.byKey(StaffReservationsKeys.cancel('morning')), findsNothing);
      expect(
        find.byKey(StaffReservationsKeys.cancel('cancelled')),
        findsNothing,
      );
    });

    testWidgets('開いたまま開始時刻を過ぎると、その予約の「キャンセル」が消える', (tester) async {
      final app = await _openStaffReservations(tester);
      expect(
        find.byKey(StaffReservationsKeys.cancel('afternoon')),
        findsOneWidget,
      );

      // 今日 15:00 の予約の開始時刻になる。
      app.clock.current = DateTime.parse('2026-11-12T15:00:00+09:00');
      await tester.pump(const Duration(hours: 1));
      await tester.pumpAndSettle();

      expect(
        find.byKey(StaffReservationsKeys.cancel('afternoon')),
        findsNothing,
      );
      expect(
        find.byKey(StaffReservationsKeys.cancel('evening')),
        findsOneWidget,
      );
    });

    testWidgets('アプリが前面に戻ると、その時点の時刻で描き直す（スリープ中はタイマーが進まない）', (
      tester,
    ) async {
      final app = await _openStaffReservations(tester);

      // タイマーは鳴らさずに、時計だけが 15:00 を過ぎる。
      app.clock.current = DateTime.parse('2026-11-12T15:30:00+09:00');
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(
        find.byKey(StaffReservationsKeys.cancel('afternoon')),
        findsNothing,
      );
      expect(
        find.byKey(StaffReservationsKeys.cancel('evening')),
        findsOneWidget,
      );
    });
  });

  group('キャンセル', () {
    testWidgets('「キャンセル」で確認のダイアログが出て、「戻る」では何も変わらない', (tester) async {
      final app = await _openStaffReservations(tester);

      await app.tap(StaffReservationsKeys.cancel('afternoon'));

      // A-06: アイコンと本文はなく、題名はお客さんの名前、内容の箱に日時とメニュー。
      expect(find.byType(CancelReservationDialog), findsOneWidget);
      expect(find.text('ゲスト-A1B2 様の予約をキャンセル'), findsOneWidget);
      final dialog = tester.widget<AppDialog>(find.byType(AppDialog));
      expect(dialog.tone, AppDialogTone.danger);
      expect(dialog.icon, isNull);
      expect(dialog.message, isNull);
      expect(dialog.details, [
        (label: '日時', value: '11月12日（木）15:00〜'),
        (label: 'メニュー', value: '肩・首集中ケア'),
      ]);
      expect(
        _textIn(CancelReservationDialog.confirmKey, 'キャンセルを確定'),
        findsOneWidget,
      );
      expect(_textIn(CancelReservationDialog.backKey, '戻る'), findsOneWidget);
      // 理由の選択と「お客様にお知らせを送る」は置かない。
      expect(find.text('お客様にお知らせを送る'), findsNothing);

      await app.tap(CancelReservationDialog.backKey);

      expect(find.byType(CancelReservationDialog), findsNothing);
      expect(app.reservations.cancelCalls, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('「キャンセルを確定」でスタッフとしてキャンセルし、元の画面のまま「キャンセルしました」が出る', (
      tester,
    ) async {
      final app = await _openStaffReservations(tester);

      await app.tap(StaffReservationsKeys.cancel('afternoon'));
      await app.tap(CancelReservationDialog.confirmKey);

      expect(app.reservations.cancelCalls, [
        (reservationId: 'afternoon', cancelledBy: CancelledBy.staff),
      ]);
      expect(app.location, AppRoutes.staffReservations);
      expect(find.text('キャンセルしました'), findsOneWidget);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
      // 行は残り、印が「キャンセル」に替わって、「キャンセル」のボタンが消える。
      expect(
        _textIn(StaffReservationsKeys.status('afternoon'), 'キャンセル'),
        findsOneWidget,
      );
      expect(
        find.byKey(StaffReservationsKeys.cancel('afternoon')),
        findsNothing,
      );
      expect(_rowOrder(tester, _allIds), [
        'morning',
        'cancelled',
        'afternoon',
        'evening',
      ]);
    });

    testWidgets('処理中は「キャンセル」を押せず、進行表示を出す', (tester) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..cancelGate = Completer<void>();
      final app = await _openStaffReservations(
        tester,
        reservations: reservations,
      );

      await app.tap(StaffReservationsKeys.cancel('afternoon'));
      await tester.tap(find.byKey(CancelReservationDialog.confirmKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byKey(StaffReservationsKeys.cancelling('afternoon')),
        findsOneWidget,
      );
      expect(_cancelEnabled(tester, 'afternoon'), isFalse);
      expect(_cancelEnabled(tester, 'evening'), isFalse);

      reservations.cancelGate!.complete();
      await tester.pumpAndSettle();

      expect(reservations.cancelCalls, hasLength(1));
      expect(
        find.byKey(StaffReservationsKeys.cancelling('afternoon')),
        findsNothing,
      );
      expect(_cancelEnabled(tester, 'evening'), isTrue);
    });

    testWidgets('失敗すると、画面を移動せず「保存できませんでした。…」が出て、予約はそのまま', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..nextCancelError = const WriteNetworkException();
      final app = await _openStaffReservations(
        tester,
        reservations: reservations,
      );

      await app.tap(StaffReservationsKeys.cancel('afternoon'));
      await app.tap(CancelReservationDialog.confirmKey);

      expect(app.location, AppRoutes.staffReservations);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(
        find.text('保存できませんでした。通信状況を確認して、もう一度お試しください'),
        findsOneWidget,
      );
      expect(find.text('キャンセルしました'), findsNothing);
      expect(
        _textIn(StaffReservationsKeys.status('afternoon'), '予約確定'),
        findsOneWidget,
      );
      expect(_cancelEnabled(tester, 'afternoon'), isTrue);
      expect(app.logger.errors, isNotEmpty);
    });

    testWidgets('失敗の表示が出ている間も、いちばん下の予約の「キャンセル」を通知の上に出して押し直せる（#56）', (
      tester,
    ) async {
      // 一覧が画面からはみ出す数の、今日のこれからの予約（15:00〜19:30 の 30 分ごと）。
      final reservations = FakeReservationRepository(
        reservations: [
          for (var i = 0; i < 10; i++)
            _reservation(
              'r$i',
              '2026-11-12T${(15 + i ~/ 2).toString().padLeft(2, '0')}:'
                  '${i.isEven ? '00' : '30'}:00+09:00',
              durationMinutes: 30,
            ),
        ],
      )..nextCancelError = const WriteNetworkException();
      final app = await _openStaffReservations(
        tester,
        reservations: reservations,
        size: const Size(390, 844),
      );
      // 画面全体が 1 つの縦の一覧（週の日付の切り替えからカードまで）。
      final list = find.byType(ListView);
      final cancel = find.byKey(StaffReservationsKeys.cancel('r9'));

      await tester.drag(list, const Offset(0, -3000));
      await tester.pumpAndSettle();
      await app.tap(StaffReservationsKeys.cancel('r9'));
      await app.tap(CancelReservationDialog.confirmKey);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);

      // 表示が消えるのを待たずに、一覧を最後までスクロールして押し直す。
      await tester.drag(list, const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(cancel).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(SnackBar)).top),
      );
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      await app.tap(CancelReservationDialog.confirmKey);

      expect(reservations.cancelCalls.map((call) => call.reservationId), [
        'r9',
        'r9',
      ]);
    });

    testWidgets('認証の失効では、D-11 のダイアログを出し、ボタンでログアウトしてログイン画面に移る（要件 63）', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..nextCancelError = const WriteSessionExpiredException();
      final app = await _openStaffReservations(
        tester,
        reservations: reservations,
      );

      await app.tap(StaffReservationsKeys.cancel('afternoon'));
      await app.tap(CancelReservationDialog.confirmKey);
      await acceptSessionExpired(app);

      expect(app.auth.calls, contains('signOut'));
      expect(app.location, AppRoutes.login);
    });

    testWidgets(
      'キャンセルの間に画面を離れても、認証の失効なら移った先で D-11 を出し、ボタンでログアウトする（#87 要件 36）',
      (
        tester,
      ) async {
        final reservations = FakeReservationRepository(
          reservations: _sampleReservations(),
        )..cancelGate = Completer<void>();
        final app = await _openStaffReservations(
          tester,
          reservations: reservations,
        );

        await app.tap(StaffReservationsKeys.cancel('afternoon'));
        await tester.tap(find.byKey(CancelReservationDialog.confirmKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await app.tap(AppTabKeys.staffSchedule);
        expect(app.location, AppRoutes.staffSchedule);
        reservations
          ..nextCancelError = const WriteSessionExpiredException()
          ..cancelGate!.complete();
        await tester.pumpAndSettle();

        expect(app.location, AppRoutes.staffSchedule);
        await acceptSessionExpired(app);

        expect(app.auth.calls, contains('signOut'));
        expect(app.location, AppRoutes.login);
      },
    );

    testWidgets('開始時刻の直前にルールに拒否されたら、ログイン画面に戻さず「保存できませんでした。…」を出す', (
      tester,
    ) async {
      // サーバーに届いた時点で開始時刻を過ぎていて、permission-denied になった。
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..nextCancelError = const WriteSessionExpiredException();
      final app = await _openStaffReservations(
        tester,
        reservations: reservations,
        now: DateTime.parse('2026-11-12T14:59:30+09:00'),
      );

      await app.tap(StaffReservationsKeys.cancel('afternoon'));
      await app.tap(CancelReservationDialog.confirmKey);

      expect(app.location, AppRoutes.staffReservations);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(app.auth.currentUser, isNotNull);
    });

    testWidgets('確認のダイアログを開いている間に開始時刻を過ぎたら、キャンセルせずに「キャンセル」を消す', (
      tester,
    ) async {
      final app = await _openStaffReservations(tester);

      await app.tap(StaffReservationsKeys.cancel('afternoon'));
      app.clock.current = DateTime.parse('2026-11-12T15:00:00+09:00');
      await app.tap(CancelReservationDialog.confirmKey);

      expect(app.reservations.cancelCalls, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      expect(
        find.byKey(StaffReservationsKeys.cancel('afternoon')),
        findsNothing,
      );
    });

    testWidgets('確認の間にお客さんがキャンセルしていたら、「キャンセルしました」を出さず、失敗として出す', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      final app = await _openStaffReservations(
        tester,
        reservations: reservations,
      );

      await app.tap(StaffReservationsKeys.cancel('afternoon'));
      final index = reservations.reservations.indexWhere(
        (r) => r.id == 'afternoon',
      );
      reservations.reservations[index] = reservations.reservations[index]
          .copyWith(
            status: ReservationStatus.cancelled,
            cancelledBy: CancelledBy.customer,
          );
      await app.tap(CancelReservationDialog.confirmKey);

      expect(find.text('キャンセルしました'), findsNothing);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
    });
  });

  group('閉じている途中に、もう一度開いたとき（#278）', () {
    /// 下のタブで管理者のホームに移り、閉じるアニメーションが終わる前に、
    /// 下のタブでスタッフの予約一覧をもう一度開く。
    Future<void> reopenWhileClosing(WidgetTester tester, AppHarness app) async {
      await tester.tap(find.byKey(AppTabKeys.staffHome));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(app.location, AppRoutes.staffHome);
      await tester.tap(find.byKey(AppTabKeys.staffReservations));
      // キャンセルの処理中は進行表示が回り続けるので、落ち着くまでは待たない。
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(app.location, AppRoutes.staffReservations);
    }

    testWidgets('前の画面で選んだ日付を引き継がず、今日から始まる', (tester) async {
      final app = await _openStaffReservations(tester);
      await app.tap(StaffReservationsKeys.nextWeek);

      await reopenWhileClosing(tester, app);

      expect(find.byKey(StaffReservationsKeys.day(_today)), findsOneWidget);
      expect(_selectedDay(tester, _thisWeek), _today);
    });

    testWidgets('前の画面の絞り込みを引き継がず、「すべて」から始まる', (tester) async {
      final app = await _openStaffReservations(tester);
      await app.tap(
        StaffReservationsKeys.filter(ReservationDisplayStatus.visited),
      );
      expect(_rowOrder(tester, _allIds), ['morning']);

      await reopenWhileClosing(tester, app);

      expect(_rowOrder(tester, _allIds), [
        'morning',
        'cancelled',
        'afternoon',
        'evening',
      ]);
    });

    testWidgets('前の画面のキャンセルの処理中を引き継がず、「キャンセル」を押せる', (tester) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..cancelGate = Completer<void>();
      final app = await _openStaffReservations(
        tester,
        reservations: reservations,
      );
      await app.tap(StaffReservationsKeys.cancel('afternoon'));
      await tester.tap(find.byKey(CancelReservationDialog.confirmKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(_cancelEnabled(tester, 'evening'), isFalse);

      await reopenWhileClosing(tester, app);

      expect(
        find.byKey(StaffReservationsKeys.cancelling('afternoon')),
        findsNothing,
      );
      expect(_cancelEnabled(tester, 'evening'), isTrue);

      // 閉じかけの画面で始めたキャンセルが終わると、開き直した画面にも、予約の購読から
      // 「キャンセル」の表示が届く。
      reservations.cancelGate!.complete();
      await tester.pumpAndSettle();

      expect(
        _textIn(StaffReservationsKeys.status('afternoon'), 'キャンセル'),
        findsOneWidget,
      );
      expect(
        find.byKey(StaffReservationsKeys.cancelling('afternoon')),
        findsNothing,
      );
    });
  });

  testWidgets('下部タブの「予約」から開ける', (tester) async {
    final app = await _openStaffReservations(tester);
    await app.tap(AppTabKeys.staffSchedule);

    await app.tap(AppTabKeys.staffReservations);

    expect(app.location, AppRoutes.staffReservations);
    expect(
      find.byKey(AppPageKeys.of(AppRoutes.staffReservations)),
      findsOneWidget,
    );
    expect(find.byKey(StaffReservationsKeys.date), findsOneWidget);
  });

  testWidgets('予約が多い日も、最後の予約の「キャンセル」が下のタブに隠れない位置までスクロールできる', (
    tester,
  ) async {
    await _openStaffReservations(
      tester,
      size: const Size(390, 844),
      reservations: FakeReservationRepository(
        reservations: [
          for (var hour = 10; hour < 20; hour++)
            _reservation('r$hour', '2026-11-12T$hour:00:00+09:00'),
        ],
      ),
    );

    await tester.drag(find.byType(ListView), const Offset(0, -5000));
    await tester.pumpAndSettle();

    expect(
      tester.getRect(find.byKey(StaffReservationsKeys.cancel('r19'))).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(AppTabBar)).top),
    );
  });
}
