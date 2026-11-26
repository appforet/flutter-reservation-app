import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_glass_tab_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/cancel_reservation_dialog.dart';
import 'package:reservation_app/features/staff_reservation/presentation/staff_reservations_page.dart';
import 'package:reservation_app/features/staff_reservation/presentation/staff_reservations_providers.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/session_expired.dart';

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

/// 日本時間 2026-11-12（木）14:00（構成案のスタッフの予約一覧と同じ想定）。
final DateTime _now = DateTime.parse('2026-11-12T14:00:00+09:00');

Reservation _reservation(
  String id,
  String startAt, {
  String menuName = '全身整体 60分',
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

/// 構成案と同じ今日の 4 件（登録の順は開始時刻の順にしない）と、前後の日の予約。
List<Reservation> _sampleReservations() => [
  _reservation(
    'evening',
    '2026-11-12T18:00:00+09:00',
    menuName: '肩・首集中ケア 30分',
    durationMinutes: 30,
    customerName: '鈴木 一郎',
  ),
  _reservation('morning', '2026-11-12T10:00:00+09:00'),
  _reservation(
    'cancelled',
    '2026-11-12T13:00:00+09:00',
    menuName: '全身整体 90分',
    durationMinutes: 90,
    customerName: '佐藤 健',
    status: ReservationStatus.cancelled,
    cancelledBy: CancelledBy.customer,
  ),
  _reservation(
    'afternoon',
    '2026-11-12T15:00:00+09:00',
    menuName: '肩・首集中ケア 30分',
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

/// スタッフでログインして、スタッフの予約一覧を開く。
Future<AppHarness> _openStaffReservations(
  WidgetTester tester, {
  FakeReservationRepository? reservations,
  DateTime? now,
  bool settle = true,
  Size size = const Size(390, 1200),
}) async {
  final app = await AppHarness.pump(
    tester,
    size: size,
    auth: FakeAuthRepository(signedInUser: _staff),
    reservations:
        reservations ??
        FakeReservationRepository(reservations: _sampleReservations()),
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

/// 日付の切り替えの真ん中に出ている文字。
Finder _dateText(String text) => _textIn(StaffReservationsKeys.date, text);

/// [id] の予約の「キャンセル」が押せるか。
bool _cancelEnabled(WidgetTester tester, String id) =>
    tester
        .widget<OutlinedButton>(find.byKey(StaffReservationsKeys.cancel(id)))
        .onPressed !=
    null;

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
    testWidgets('最初に開いたとき、今日の予約が開始時刻の順に出る', (tester) async {
      await _openStaffReservations(tester);

      expect(find.widgetWithText(AppBar, '予約一覧'), findsOneWidget);
      expect(_rowOrder(tester, _allIds), [
        'morning',
        'cancelled',
        'afternoon',
        'evening',
      ]);
    });

    testWidgets('各行に開始時刻と終了時刻・メニュー名・お客さんのお名前・状態の印が出る', (tester) async {
      await _openStaffReservations(tester);

      final row = StaffReservationsKeys.row('afternoon');
      expect(_textIn(row, '15:00'), findsOneWidget);
      expect(_textIn(row, '〜15:30'), findsOneWidget);
      expect(_textIn(row, '肩・首集中ケア 30分'), findsOneWidget);
      expect(_textIn(row, 'ゲスト-A1B2'), findsOneWidget);
      expect(
        _textIn(StaffReservationsKeys.status('afternoon'), '予約済み'),
        findsOneWidget,
      );
    });

    testWidgets('キャンセル済みの予約には、誰がキャンセルしたか（お客さん／スタッフ）の印が出る', (
      tester,
    ) async {
      final app = await _openStaffReservations(tester);

      expect(
        _textIn(StaffReservationsKeys.status('cancelled'), 'キャンセル済み（お客さん）'),
        findsOneWidget,
      );

      app.container
          .read(staffSelectedDateProvider.notifier)
          .select(const JstDate(2026, 11, 11));
      await tester.pumpAndSettle();
      expect(
        _textIn(StaffReservationsKeys.status('yesterday'), 'キャンセル済み（スタッフ）'),
        findsOneWidget,
      );
    });

    testWidgets('スマホの幅（390）でも、状態の印は 1 行に収まる', (tester) async {
      await _openStaffReservations(tester);

      for (final (id, label) in [
        ('cancelled', 'キャンセル済み（お客さん）'),
        ('afternoon', '予約済み'),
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
        // 開始時刻・終了時刻・メニュー名・状態の印・「キャンセル」。
        findsNWidgets(5),
      );
    });

    testWidgets('日付の切り替えに「‹ 11月12日（木） ›」と、今日の「今日」の印（ピンク）が出る', (
      tester,
    ) async {
      await _openStaffReservations(tester);

      expect(_dateText('11月12日（木）'), findsOneWidget);
      expect(find.byKey(StaffReservationsKeys.previousDay), findsOneWidget);
      expect(find.byKey(StaffReservationsKeys.nextDay), findsOneWidget);
      expect(find.byTooltip('前の日'), findsOneWidget);
      expect(find.byTooltip('次の日'), findsOneWidget);
      expect(
        _textIn(StaffReservationsKeys.todayBadge, '今日'),
        findsOneWidget,
      );
      final badge = tester.widget<DecoratedBox>(
        find.byKey(StaffReservationsKeys.todayBadge),
      );
      expect(
        (badge.decoration as BoxDecoration).color,
        AppColors.accentSoft,
      );
    });

    testWidgets('「›」「‹」で日付を変えると、その日の予約が開始時刻の順に出て、今日でなければ「今日」の印は出ない', (
      tester,
    ) async {
      final app = await _openStaffReservations(tester);

      await app.tap(StaffReservationsKeys.nextDay);

      expect(_dateText('11月13日（金）'), findsOneWidget);
      expect(find.byKey(StaffReservationsKeys.todayBadge), findsNothing);
      expect(_rowOrder(tester, _allIds), ['tomorrow']);

      await app.tap(StaffReservationsKeys.previousDay);
      await app.tap(StaffReservationsKeys.previousDay);

      expect(_dateText('11月11日（水）'), findsOneWidget);
      expect(find.byKey(StaffReservationsKeys.todayBadge), findsNothing);
      expect(_rowOrder(tester, _allIds), ['yesterday']);
      expect(app.reservations.watchedDates, [
        const JstDate(2026, 11, 12),
        const JstDate(2026, 11, 13),
        const JstDate(2026, 11, 12),
        const JstDate(2026, 11, 11),
      ]);
    });

    testWidgets('日付の真ん中を押すと日付を選べ、選んだ日の予約が出る', (tester) async {
      final app = await _openStaffReservations(tester);

      await app.tap(StaffReservationsKeys.date);
      final dialog = find.byType(DatePickerDialog);
      expect(dialog, findsOneWidget);
      await tester.tap(
        find.descendant(of: dialog, matching: find.text('13')),
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(_dateText('11月13日（金）'), findsOneWidget);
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

    testWidgets('日本時間の 0:30 に開くと、日本時間の今日（UTC では前の日）の予約が出る', (
      tester,
    ) async {
      final app = await _openStaffReservations(
        tester,
        now: DateTime.parse('2026-11-12T00:30:00+09:00'),
      );

      expect(_dateText('11月12日（木）'), findsOneWidget);
      expect(find.byKey(StaffReservationsKeys.todayBadge), findsOneWidget);
      expect(app.reservations.watchedDates, [const JstDate(2026, 11, 12)]);
    });

    testWidgets('別のタブから戻ると、また今日から始まる', (tester) async {
      final app = await _openStaffReservations(tester);
      await app.tap(StaffReservationsKeys.nextDay);
      expect(_dateText('11月13日（金）'), findsOneWidget);

      await app.tap(AppTabKeys.staffSettings);
      await app.tap(AppTabKeys.staffReservations);

      expect(_dateText('11月12日（木）'), findsOneWidget);
    });

    testWidgets('開いたまま日本時間の 0:00 を過ぎると、「今日」の印が消える（選んだ日はそのまま）', (
      tester,
    ) async {
      final app = await _openStaffReservations(tester);
      expect(find.byKey(StaffReservationsKeys.todayBadge), findsOneWidget);

      app.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
      await tester.pump(const Duration(hours: 10));
      await tester.pumpAndSettle();

      expect(_dateText('11月12日（木）'), findsOneWidget);
      expect(find.byKey(StaffReservationsKeys.todayBadge), findsNothing);

      await app.tap(StaffReservationsKeys.nextDay);
      expect(find.byKey(StaffReservationsKeys.todayBadge), findsOneWidget);
    });

    testWidgets('その日に予約がないとき「この日の予約はありません」が出る', (tester) async {
      final app = await _openStaffReservations(tester);

      await app.tap(StaffReservationsKeys.nextDay);
      await app.tap(StaffReservationsKeys.nextDay);

      expect(find.byKey(StaffReservationsKeys.empty), findsOneWidget);
      expect(find.text('この日の予約はありません'), findsOneWidget);
      expect(find.byKey(StaffReservationsKeys.list), findsNothing);
    });

    testWidgets('読み込み中は進行表示を出し、日付の切り替えは出したまま', (tester) async {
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

      reservations.watched.error = null;
      await app.tap(AsyncSectionKeys.retry);

      expect(find.byKey(AsyncSectionKeys.failed), findsNothing);
      expect(find.byKey(StaffReservationsKeys.list), findsOneWidget);
    });

    testWidgets('これからの予約済みの予約には当日でも「キャンセル」が出て、開始時刻を過ぎた予約とキャンセル済みには出ない', (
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

    expect(find.byKey(StaffReservationsKeys.cancel('afternoon')), findsNothing);
    expect(
      find.byKey(StaffReservationsKeys.cancel('evening')),
      findsOneWidget,
    );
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
        (label: 'メニュー', value: '肩・首集中ケア 30分'),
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

    testWidgets('「キャンセルする」でスタッフとしてキャンセルし、元の画面のまま「キャンセルしました」が出る', (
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
      // 行は残り、「キャンセル済み（スタッフ）」に替わって「キャンセル」が消える。
      expect(
        _textIn(StaffReservationsKeys.status('afternoon'), 'キャンセル済み（スタッフ）'),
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
        _textIn(StaffReservationsKeys.status('afternoon'), '予約済み'),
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
      final list = find.byKey(StaffReservationsKeys.list);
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

    testWidgets('認証の失効では、D-11 のダイアログを出し、ボタンでログアウトしてログイン画面に戻る（要件 63）', (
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
        await app.tap(AppTabKeys.staffSettings);
        expect(app.location, AppRoutes.staffSettings);
        reservations
          ..nextCancelError = const WriteSessionExpiredException()
          ..cancelGate!.complete();
        await tester.pumpAndSettle();

        expect(app.location, AppRoutes.staffSettings);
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

  testWidgets('下部タブの「予約一覧」から開ける', (tester) async {
    final app = await _openStaffReservations(tester);
    await app.tap(AppTabKeys.staffSettings);

    await app.tap(AppTabKeys.staffReservations);

    expect(app.location, AppRoutes.staffReservations);
    expect(
      find.byKey(AppPageKeys.of(AppRoutes.staffReservations)),
      findsOneWidget,
    );
    expect(find.byKey(StaffReservationsKeys.date), findsOneWidget);
  });

  testWidgets('予約が多い日も、最後の予約の「キャンセル」が浮いたタブバーに隠れない位置までスクロールできる', (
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

    await tester.drag(
      find.byKey(StaffReservationsKeys.list),
      const Offset(0, -5000),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getRect(find.byKey(StaffReservationsKeys.cancel('r19'))).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(AppGlassTabBar)).top),
    );
  });
}
