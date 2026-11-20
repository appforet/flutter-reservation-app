import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/cancel_reservation_dialog.dart';
import 'package:reservation_app/features/reservation/presentation/customer_reservations_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_reservation_repository.dart';

const _customer = AuthUser(
  uid: 'customer-1',
  isAnonymous: true,
  displayName: 'ゲスト-A1B2',
);

/// 日本時間 2026-11-12（木）14:00（構成案の予約一覧と同じ想定）。
final DateTime _now = DateTime.parse('2026-11-12T14:00:00+09:00');

Reservation _reservation(
  String id,
  String startAt, {
  String menuName = '全身整体 60分',
  int durationMinutes = 60,
  int priceYen = 6000,
  ReservationStatus status = ReservationStatus.booked,
  CancelledBy? cancelledBy,
}) => Reservation(
  id: id,
  menuName: menuName,
  durationMinutes: durationMinutes,
  priceYen: priceYen,
  startAt: DateTime.parse(startAt),
  status: status,
  cancelledBy: cancelledBy,
);

/// 構成案の予約一覧と同じ並びの予約に、開始時刻を過ぎた今日の予約と、
/// スタッフがキャンセルした予約を足したもの。
List<Reservation> _sampleReservations() => [
  _reservation(
    'today',
    '2026-11-12T18:00:00+09:00',
    menuName: '肩・首集中ケア 30分',
    durationMinutes: 30,
    priceYen: 3500,
  ),
  _reservation('tomorrow', '2026-11-13T10:00:00+09:00'),
  _reservation(
    'later',
    '2026-11-20T15:00:00+09:00',
    menuName: '全身整体 90分',
    durationMinutes: 90,
    priceYen: 8500,
  ),
  _reservation(
    'cancelled-by-customer',
    '2026-11-10T11:00:00+09:00',
    status: ReservationStatus.cancelled,
    cancelledBy: CancelledBy.customer,
  ),
  _reservation(
    'past-booked',
    '2026-11-03T16:00:00+09:00',
    menuName: '肩・首集中ケア 30分',
    durationMinutes: 30,
    priceYen: 3500,
  ),
  _reservation('started', '2026-11-12T10:00:00+09:00'),
  _reservation(
    'cancelled-by-staff',
    '2026-11-25T10:00:00+09:00',
    status: ReservationStatus.cancelled,
    cancelledBy: CancelledBy.staff,
  ),
];

/// すべての行を一度に出せる、縦に長い画面。
const _tallScreen = Size(390, 2000);

/// お客さんでログインして、予約一覧を開く。
Future<AppHarness> _openReservations(
  WidgetTester tester, {
  FakeReservationRepository? reservations,
  bool settle = true,
  Size size = const Size(390, 844),
}) async {
  final app = await AppHarness.pump(
    tester,
    size: size,
    auth: FakeAuthRepository(signedInUser: _customer),
    reservations:
        reservations ??
        FakeReservationRepository(reservations: _sampleReservations()),
    now: _now,
  );
  app.router.go(AppRoutes.reservations);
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

/// [key] の部品の上の端の位置。
double _top(WidgetTester tester, Key key) =>
    tester.getTopLeft(find.byKey(key)).dy;

/// [ids] の行を、上から順に並べたもの。
List<String> _rowOrder(WidgetTester tester, List<String> ids) => [...ids]
  ..sort(
    (a, b) => _top(
      tester,
      CustomerReservationsKeys.row(a),
    ).compareTo(_top(tester, CustomerReservationsKeys.row(b))),
  );

/// [id] の行が、「過去の予約・キャンセル済み」の見出しより下にあるか。
bool _isInPast(WidgetTester tester, String id) =>
    _top(tester, CustomerReservationsKeys.row(id)) >
    _top(tester, CustomerReservationsKeys.pastHeading);

/// [id] の行の「キャンセル」を押して、確認のダイアログを出す。
Future<void> _tapCancel(AppHarness app, String id) =>
    app.tap(CustomerReservationsKeys.cancel(id));

void main() {
  group('表示', () {
    testWidgets('見出し「予約一覧」の下に、これからの予約（近い順）と過去の予約・キャンセル済み（新しい順）が分かれて出る', (
      tester,
    ) async {
      // 縦に長い画面にして、すべての行を一度に出す。
      await _openReservations(tester, size: _tallScreen);

      expect(find.widgetWithText(AppBar, '予約一覧'), findsOneWidget);
      expect(
        _textIn(CustomerReservationsKeys.upcomingHeading, 'これからの予約'),
        findsOneWidget,
      );
      expect(
        _textIn(CustomerReservationsKeys.pastHeading, '過去の予約・キャンセル済み'),
        findsOneWidget,
      );

      const upcoming = ['today', 'tomorrow', 'later'];
      const past = [
        'cancelled-by-staff',
        'started',
        'cancelled-by-customer',
        'past-booked',
      ];
      expect(_rowOrder(tester, [...upcoming, ...past]), [
        ...upcoming,
        ...past,
      ]);
      for (final id in upcoming) {
        expect(_isInPast(tester, id), isFalse, reason: id);
      }
      for (final id in past) {
        expect(_isInPast(tester, id), isTrue, reason: id);
      }
    });

    testWidgets('各行に日時（開始〜終了）・メニュー名・料金・状態の印が出る', (tester) async {
      await _openReservations(tester, size: _tallScreen);

      final tomorrow = CustomerReservationsKeys.row('tomorrow');
      expect(_textIn(tomorrow, '11月13日（金）10:00〜11:00'), findsOneWidget);
      expect(_textIn(tomorrow, '全身整体 60分'), findsOneWidget);
      expect(_textIn(tomorrow, '6,000円'), findsOneWidget);
      expect(
        _textIn(CustomerReservationsKeys.status('tomorrow'), '予約済み'),
        findsOneWidget,
      );

      final later = CustomerReservationsKeys.row('later');
      expect(_textIn(later, '11月20日（金）15:00〜16:30'), findsOneWidget);
      expect(_textIn(later, '8,500円'), findsOneWidget);
    });

    testWidgets('キャンセル済みの予約には、誰がキャンセルしたか（お客さん／スタッフ）の印が出る', (
      tester,
    ) async {
      await _openReservations(tester, size: _tallScreen);

      expect(
        _textIn(
          CustomerReservationsKeys.status('cancelled-by-customer'),
          'キャンセル済み（お客さん）',
        ),
        findsOneWidget,
      );
      expect(
        _textIn(
          CustomerReservationsKeys.status('cancelled-by-staff'),
          'キャンセル済み（スタッフ）',
        ),
        findsOneWidget,
      );
      // 開始時刻を過ぎた予約済みの予約は、過去の予約に「予約済み」のまま出る。
      expect(
        _textIn(CustomerReservationsKeys.status('started'), '予約済み'),
        findsOneWidget,
      );
      // 過去の予約・キャンセル済みには「キャンセル」を出さない。
      for (final id in ['cancelled-by-customer', 'started', 'past-booked']) {
        expect(find.byKey(CustomerReservationsKeys.cancel(id)), findsNothing);
      }
    });

    testWidgets('前日までの予約には「キャンセル」、当日の予約には「当日のキャンセルは店舗へお電話ください」が出る', (
      tester,
    ) async {
      await _openReservations(tester);

      expect(
        find.byKey(CustomerReservationsKeys.cancel('tomorrow')),
        findsOneWidget,
      );
      expect(
        find.byKey(CustomerReservationsKeys.sameDayNotice('tomorrow')),
        findsNothing,
      );
      expect(
        find.byKey(CustomerReservationsKeys.cancel('today')),
        findsNothing,
      );
      expect(
        _textIn(
          CustomerReservationsKeys.row('today'),
          '当日のキャンセルは店舗へお電話ください',
        ),
        findsOneWidget,
      );
    });

    testWidgets('浮いた「予約する」ボタンとメニューの画像を置かない（#33 要件 4・24）', (tester) async {
      await _openReservations(tester);

      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('予約が 1 件もないとき「予約はまだありません」と「予約する」が出て、「予約する」でメニュー選択に移る', (
      tester,
    ) async {
      final app = await _openReservations(
        tester,
        reservations: FakeReservationRepository(),
      );

      expect(
        _textIn(CustomerReservationsKeys.empty, '予約はまだありません'),
        findsOneWidget,
      );
      expect(
        _textIn(CustomerReservationsKeys.reserveButton, '予約する'),
        findsOneWidget,
      );
      expect(
        find.byKey(CustomerReservationsKeys.upcomingHeading),
        findsNothing,
      );

      await app.tap(CustomerReservationsKeys.reserveButton);

      expect(app.location, AppRoutes.reserve);
    });

    testWidgets('読み込み中は進行表示を出す', (tester) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.hold = true;
      await _openReservations(
        tester,
        reservations: reservations,
        settle: false,
      );

      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
      expect(find.byKey(CustomerReservationsKeys.list), findsNothing);

      reservations.watched.release();
      await tester.pumpAndSettle();

      expect(find.byKey(AsyncSectionKeys.loading), findsNothing);
      expect(find.byKey(CustomerReservationsKeys.list), findsOneWidget);
    });

    testWidgets('読み込みに失敗すると「読み込めませんでした」と「再試行」が出て、再試行で読み直す', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      final app = await _openReservations(tester, reservations: reservations);

      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      expect(find.text('読み込めませんでした'), findsOneWidget);
      expect(find.byKey(CustomerReservationsKeys.list), findsNothing);

      reservations.watched.error = null;
      await app.tap(AsyncSectionKeys.retry);

      expect(find.byKey(AsyncSectionKeys.failed), findsNothing);
      expect(find.byKey(CustomerReservationsKeys.list), findsOneWidget);
    });

    testWidgets('ログイン中のお客さんの予約を購読する', (tester) async {
      final reservations = FakeReservationRepository();
      await _openReservations(tester, reservations: reservations);

      expect(reservations.watchedCustomerUids, contains(_customer.uid));
    });

    testWidgets('開いたまま開始時刻を過ぎると、その予約は過去の予約に移る', (tester) async {
      final app = await _openReservations(tester);
      expect(find.byKey(CustomerReservationsKeys.pastHeading), findsOneWidget);
      expect(_isInPast(tester, 'today'), isFalse);

      // 今日 18:00 の予約の開始時刻になる。
      app.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
      await tester.pump(const Duration(hours: 4));
      await tester.pumpAndSettle();

      expect(_isInPast(tester, 'today'), isTrue);
    });

    testWidgets('タイマーが時計より少し早く鳴っても、仕掛け直して、開始時刻に過去の予約へ移す', (
      tester,
    ) async {
      final app = await _openReservations(tester);

      // 時計がまだ 18:00 の 1 ミリ秒前のときに、18:00 のタイマーが鳴る。
      app.clock.current = DateTime.parse(
        '2026-11-12T18:00:00+09:00',
      ).subtract(const Duration(milliseconds: 1));
      await tester.pump(const Duration(hours: 4));
      expect(_isInPast(tester, 'today'), isFalse);

      app.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();

      expect(_isInPast(tester, 'today'), isTrue);
    });

    testWidgets('アプリが前面に戻ると、その時点の時刻で分け直す（スリープ中はタイマーが進まない）', (
      tester,
    ) async {
      final app = await _openReservations(tester);

      // タイマーは鳴らさずに、時計だけが 18:00 を過ぎる。
      app.clock.current = DateTime.parse('2026-11-12T18:30:00+09:00');
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(_isInPast(tester, 'today'), isTrue);
    });

    testWidgets('開いたまま予約日の 0:00 になると、「キャンセル」が「当日のキャンセルは店舗へお電話ください」に替わる', (
      tester,
    ) async {
      // 今日の予約がない状態（次に描き直すのは 0:00）。
      final app = await _openReservations(
        tester,
        reservations: FakeReservationRepository(
          reservations: [_reservation('tomorrow', '2026-11-13T10:00:00+09:00')],
        ),
      );
      expect(
        find.byKey(CustomerReservationsKeys.cancel('tomorrow')),
        findsOneWidget,
      );

      app.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
      await tester.pump(const Duration(hours: 10));
      await tester.pumpAndSettle();

      expect(
        find.byKey(CustomerReservationsKeys.cancel('tomorrow')),
        findsNothing,
      );
      expect(
        find.byKey(CustomerReservationsKeys.sameDayNotice('tomorrow')),
        findsOneWidget,
      );
    });
  });

  group('キャンセル', () {
    testWidgets('「キャンセル」で確認のダイアログが出て、「戻る」では何も変わらない', (tester) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      final app = await _openReservations(tester, reservations: reservations);

      await _tapCancel(app, 'tomorrow');

      expect(find.byType(CancelReservationDialog), findsOneWidget);
      expect(find.text('この予約をキャンセルしますか？'), findsOneWidget);
      expect(
        _textIn(CancelReservationDialog.confirmKey, 'キャンセルする'),
        findsOneWidget,
      );
      expect(_textIn(CancelReservationDialog.backKey, '戻る'), findsOneWidget);

      await app.tap(CancelReservationDialog.backKey);

      expect(find.byType(CancelReservationDialog), findsNothing);
      expect(reservations.cancelCalls, isEmpty);
      expect(
        find.byKey(CustomerReservationsKeys.cancel('tomorrow')),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('「キャンセルする」でお客さんとしてキャンセルし、元の画面のまま「キャンセルしました」が出る', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      final app = await _openReservations(tester, reservations: reservations);

      await _tapCancel(app, 'tomorrow');
      await app.tap(CancelReservationDialog.confirmKey);

      expect(reservations.cancelCalls, [
        (reservationId: 'tomorrow', cancelledBy: CancelledBy.customer),
      ]);
      expect(app.location, AppRoutes.reservations);
      expect(find.text('キャンセルしました'), findsOneWidget);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
      // キャンセルした予約は、過去の予約・キャンセル済みに「キャンセル済み（お客さん）」で移る。
      await tester.ensureVisible(
        find.byKey(CustomerReservationsKeys.row('tomorrow')),
      );
      expect(_isInPast(tester, 'tomorrow'), isTrue);
      expect(
        _textIn(
          CustomerReservationsKeys.status('tomorrow'),
          'キャンセル済み（お客さん）',
        ),
        findsOneWidget,
      );
    });

    testWidgets('処理中は「キャンセル」を押せず、進行表示を出す', (tester) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..cancelGate = Completer<void>();
      final app = await _openReservations(tester, reservations: reservations);

      await _tapCancel(app, 'tomorrow');
      // 進行表示が回り続けるので、pumpAndSettle は使わない。
      await tester.tap(find.byKey(CancelReservationDialog.confirmKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byKey(CustomerReservationsKeys.cancelling('tomorrow')),
        findsOneWidget,
      );
      for (final id in ['tomorrow', 'later']) {
        await tester.ensureVisible(
          find.byKey(CustomerReservationsKeys.cancel(id)),
        );
        expect(
          tester
              .widget<OutlinedButton>(
                find.byKey(CustomerReservationsKeys.cancel(id)),
              )
              .onPressed,
          isNull,
          reason: id,
        );
      }

      // 処理中に押しても、ダイアログは出ず、もう一度キャンセルしない。
      await tester.tap(
        find.byKey(CustomerReservationsKeys.cancel('later')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(find.byType(CancelReservationDialog), findsNothing);

      reservations.cancelGate!.complete();
      await tester.pumpAndSettle();

      expect(reservations.cancelCalls, hasLength(1));
      expect(
        find.byKey(CustomerReservationsKeys.cancelling('tomorrow')),
        findsNothing,
      );
      expect(find.text('キャンセルしました'), findsOneWidget);
    });

    for (final (name, error) in [
      ('通信の失敗', const WriteNetworkException()),
      ('15 秒のタイムアウト', WriteNetworkException(TimeoutException('15 秒'))),
    ]) {
      testWidgets('$nameでは、画面を移動せず「保存できませんでした。…」が出て、予約はそのまま', (
        tester,
      ) async {
        final reservations = FakeReservationRepository(
          reservations: _sampleReservations(),
        )..nextCancelError = error;
        final app = await _openReservations(tester, reservations: reservations);

        await _tapCancel(app, 'tomorrow');
        await app.tap(CancelReservationDialog.confirmKey);

        expect(app.location, AppRoutes.reservations);
        expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
        expect(
          find.text('保存できませんでした。通信状況を確認して、もう一度お試しください'),
          findsOneWidget,
        );
        expect(find.text('キャンセルしました'), findsNothing);
        expect(_isInPast(tester, 'tomorrow'), isFalse);
        // もう一度押せる。
        expect(
          tester
              .widget<OutlinedButton>(
                find.byKey(CustomerReservationsKeys.cancel('tomorrow')),
              )
              .onPressed,
          isNotNull,
        );
        expect(app.logger.errors, isNotEmpty);
      });
    }

    // いまの Flutter では、Navigator がダイアログを開くときに次の描画まで入力を
    // 受け付けないので、画面のガード（_cancelInProgress）がなくても通る。ガードは
    // 念のためのもので、このテストは、ダイアログが 1 つだけ開くことを確かめる。
    testWidgets('「キャンセル」をダイアログが出る前に二度押しても、確認のダイアログは 1 つだけ', (
      tester,
    ) async {
      final app = await _openReservations(tester);

      final cancel = find.byKey(CustomerReservationsKeys.cancel('tomorrow'));
      await tester.tap(cancel);
      await tester.tap(cancel, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.byType(CancelReservationDialog), findsOneWidget);
      await app.tap(CancelReservationDialog.backKey);
      expect(find.byType(CancelReservationDialog), findsNothing);
      // 閉じたあとは、また押せる。
      await _tapCancel(app, 'tomorrow');
      expect(find.byType(CancelReservationDialog), findsOneWidget);
    });

    testWidgets('前のキャンセルが失敗したあと、確認の間に 0:00 を過ぎても、失敗の表示をもう一度出さない', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..nextCancelError = const WriteNetworkException();
      final app = await _openReservations(
        tester,
        reservations: reservations,
        size: _tallScreen,
      );

      await _tapCancel(app, 'tomorrow');
      await app.tap(CancelReservationDialog.confirmKey);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      // 失敗の表示が消えるのを待つ。
      ScaffoldMessenger.of(
        tester.element(find.byKey(CustomerReservationsKeys.list)),
      ).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      expect(find.byKey(WriteFeedbackKeys.failed), findsNothing);

      // 11 月 20 日の予約の確認を開いている間に、その日の 0:00 になる。
      await _tapCancel(app, 'later');
      app.clock.current = DateTime.parse('2026-11-20T00:00:00+09:00');
      await app.tap(CancelReservationDialog.confirmKey);

      expect(reservations.cancelCalls, hasLength(1));
      expect(find.byType(SnackBar), findsNothing);
      expect(
        find.byKey(CustomerReservationsKeys.sameDayNotice('later')),
        findsOneWidget,
      );
    });

    testWidgets('確認の間にスタッフがキャンセルしていたら、「キャンセルしました」を出さず、失敗として出す', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      final app = await _openReservations(
        tester,
        reservations: reservations,
        size: _tallScreen,
      );

      await _tapCancel(app, 'tomorrow');
      final index = reservations.reservations.indexWhere(
        (r) => r.id == 'tomorrow',
      );
      reservations.reservations[index] = reservations.reservations[index]
          .copyWith(
            status: ReservationStatus.cancelled,
            cancelledBy: CancelledBy.staff,
          );
      reservations.publish();
      await app.tap(CancelReservationDialog.confirmKey);

      expect(find.text('キャンセルしました'), findsNothing);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(
        _textIn(
          CustomerReservationsKeys.status('tomorrow'),
          'キャンセル済み（スタッフ）',
        ),
        findsOneWidget,
      );
    });

    testWidgets('予約日の 0:00 の直前にルールに拒否されたら、ログイン画面に戻さず「保存できませんでした。…」を出す', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..nextCancelError = const WriteSessionExpiredException();
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
        reservations: reservations,
        // 明日 10:00 の予約の期限（明日の 0:00）の 30 秒前。
        now: DateTime.parse('2026-11-12T23:59:30+09:00'),
      );
      app.router.go(AppRoutes.reservations);
      await tester.pumpAndSettle();

      await _tapCancel(app, 'tomorrow');
      await app.tap(CancelReservationDialog.confirmKey);

      expect(app.location, AppRoutes.reservations);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(app.auth.currentUser, isNotNull);
    });

    testWidgets('認証の失効では、ログアウトしてログイン画面に戻る（要件 63）', (tester) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..nextCancelError = const WriteSessionExpiredException();
      final app = await _openReservations(tester, reservations: reservations);

      await _tapCancel(app, 'tomorrow');
      await app.tap(CancelReservationDialog.confirmKey);

      expect(app.location, AppRoutes.login);
    });

    testWidgets('確認のダイアログを開いている間に予約日の 0:00 を過ぎたら、キャンセルせずに当日の案内に替える', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      // 今日の予約が過去の予約に移って行がずれても、すべての行が見えるようにする。
      final app = await _openReservations(
        tester,
        reservations: reservations,
        size: _tallScreen,
      );

      await _tapCancel(app, 'tomorrow');
      app.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
      await app.tap(CancelReservationDialog.confirmKey);

      expect(reservations.cancelCalls, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      expect(
        find.byKey(CustomerReservationsKeys.sameDayNotice('tomorrow')),
        findsOneWidget,
      );
    });
  });

  testWidgets('下部タブの「予約一覧」から開ける', (tester) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _customer),
      reservations: FakeReservationRepository(
        reservations: _sampleReservations(),
      ),
      now: _now,
    );

    await app.tap(AppTabKeys.customerReservations);

    expect(app.location, AppRoutes.reservations);
    expect(find.byKey(CustomerReservationsKeys.list), findsOneWidget);
  });
}
