import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/cancel_reservation_dialog.dart';
import 'package:reservation_app/features/reservation/presentation/my_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_detail_page.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';
import '../../../support/session_expired.dart';

const _customer = AuthUser(
  uid: 'customer-1',
  isAnonymous: true,
  displayName: 'ゲスト-A1B2',
);

/// 日本時間 2026-11-12（木）14:00。
final DateTime _now = DateTime.parse('2026-11-12T14:00:00+09:00');

Reservation _reservation(
  String id,
  String startAt, {
  String menuName = '全身整体',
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
    menuName: '肩・首集中ケア',
    durationMinutes: 30,
    priceYen: 3500,
  ),
  _reservation('tomorrow', '2026-11-13T10:00:00+09:00'),
  _reservation(
    'later',
    '2026-11-20T15:00:00+09:00',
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
    menuName: '肩・首集中ケア',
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

/// お客さんでログインして、[id] の予約の予約詳細を開く。
Future<AppHarness> _openDetail(
  WidgetTester tester,
  String id, {
  FakeReservationRepository? reservations,
  FakeStoreSettingsRepository? storeSettings,
  DateTime? now,
  bool settle = true,
}) async {
  final app = await AppHarness.pump(
    tester,
    size: const Size(390, 1200),
    auth: FakeAuthRepository(signedInUser: _customer),
    storeSettings: storeSettings,
    reservations:
        reservations ??
        FakeReservationRepository(reservations: _sampleReservations()),
    now: now ?? _now,
    // 最初に開くホームも予約を読むので、読み込み中のまま止めているときは待たない。
    settle: settle,
  );
  app.router.go(AppRoutes.reservationDetail(id));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
  return app;
}

Finder _textIn(Key key, String text) => find.descendant(
  of: find.byKey(key),
  matching: find.text(text),
  matchRoot: true,
);

/// 「予約をキャンセルする」を押して、確認のダイアログを出す。
Future<void> _tapCancel(AppHarness app, String id) =>
    app.tap(ReservationDetailKeys.cancel(id));

/// [id] の予約の「予約をキャンセルする」のボタン。
TextButton _cancelButton(WidgetTester tester, String id) =>
    tester.widget<TextButton>(find.byKey(ReservationDetailKeys.cancel(id)));

void main() {
  group('表示', () {
    testWidgets('これからの予約は、「予約確定」・日時・メニュー・料金・お店・期限の案内・「予約をキャンセルする」が出る', (
      tester,
    ) async {
      await _openDetail(tester, 'tomorrow');

      expect(
        find.descendant(
          of: find.byType(AppTopBar),
          matching: find.text('予約詳細'),
        ),
        findsOneWidget,
      );
      expect(
        _textIn(ReservationDetailKeys.status('tomorrow'), '予約確定'),
        findsOneWidget,
      );
      expect(find.text('11月13日（金）'), findsOneWidget);
      expect(find.text('10:00 〜 11:00'), findsOneWidget);
      expect(find.text('全身整体（60分）'), findsOneWidget);
      expect(find.text('¥6,000（税込）・お支払いは店頭にて'), findsOneWidget);
      expect(
        find.text('ななかまど整体\n東京都架空区みどり町 1-2-3 さくらビル 2F'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(ReservationDetailKeys.deadlineNotice),
          matching: find.text(
            '変更・キャンセルは前日 23:59 までアプリから行えます。それ以降はお電話でご連絡ください。',
            findRichText: true,
          ),
        ),
        findsOneWidget,
      );
      expect(
        _textIn(ReservationDetailKeys.cancel('tomorrow'), '予約をキャンセルする'),
        findsOneWidget,
      );
    });

    testWidgets('予約番号・ご要望・カレンダーに追加・日時を変更するは置かない', (tester) async {
      await _openDetail(tester, 'tomorrow');

      for (final text in ['予約番号', 'ご要望', 'カレンダーに追加', '日時を変更する']) {
        expect(find.textContaining(text), findsNothing, reason: text);
      }
    });

    testWidgets('予約日の当日は、「予約をキャンセルする」の代わりに「キャンセルの期限を過ぎました。お店へお電話ください」が出る', (
      tester,
    ) async {
      await _openDetail(tester, 'today');

      expect(
        _textIn(ReservationDetailKeys.status('today'), '予約確定'),
        findsOneWidget,
      );
      expect(find.byKey(ReservationDetailKeys.cancel('today')), findsNothing);
      expect(
        _textIn(
          ReservationDetailKeys.cancelDeadlinePassedNotice('today'),
          'キャンセルの期限を過ぎました。お店へお電話ください',
        ),
        findsOneWidget,
      );
    });

    for (final (id, label) in [
      ('started', '来店済み'),
      ('past-booked', '来店済み'),
      ('cancelled-by-customer', 'キャンセル'),
      ('cancelled-by-staff', 'キャンセル'),
    ]) {
      testWidgets('$id は「$label」と出て、期限の案内とキャンセルの操作は出さない', (tester) async {
        await _openDetail(tester, id);

        expect(
          _textIn(ReservationDetailKeys.status(id), label),
          findsOneWidget,
        );
        expect(find.byKey(ReservationDetailKeys.deadlineNotice), findsNothing);
        expect(find.byKey(ReservationDetailKeys.cancel(id)), findsNothing);
        expect(
          find.byKey(ReservationDetailKeys.cancelDeadlinePassedNotice(id)),
          findsNothing,
        );
      });
    }

    testWidgets('状態の印の Key は、下に残っているマイページの予約履歴の印と重ならない', (tester) async {
      final app = await _openDetail(tester, 'cancelled-by-staff');
      app.router.go(AppRoutes.mypage);
      await tester.pumpAndSettle();
      await app.tap(MyPageKeys.row('cancelled-by-staff'));

      // マイページから開くと、予約詳細の下に、予約履歴を出したマイページが残っている。
      expect(
        find.byKey(
          MyPageKeys.status('cancelled-by-staff'),
          skipOffstage: false,
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          ReservationDetailKeys.status('cancelled-by-staff'),
          skipOffstage: false,
        ),
        findsOneWidget,
      );
    });

    for (final (name, id) in [
      ('ない ID', 'nowhere'),
      // 他の人の予約は、ログイン中のお客さんの予約の購読に入らない。
      ('他の人の予約の ID', 'someone-else'),
    ]) {
      testWidgets('$nameを開くと「予約が見つかりません」と「マイページに戻る」が出て、押すとマイページに戻る', (
        tester,
      ) async {
        final app = await _openDetail(tester, id);

        expect(
          _textIn(ReservationDetailKeys.notFound, '予約が見つかりません'),
          findsOneWidget,
        );
        expect(
          _textIn(ReservationDetailKeys.backToMypage, 'マイページに戻る'),
          findsOneWidget,
        );

        await app.tap(ReservationDetailKeys.backToMypage);

        expect(app.location, AppRoutes.mypage);
      });
    }

    testWidgets('読み込み中は進行表示を出し、「予約が見つかりません」は出さない', (tester) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.hold = true;
      await _openDetail(
        tester,
        'tomorrow',
        reservations: reservations,
        settle: false,
      );

      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
      expect(find.byKey(ReservationDetailKeys.notFound), findsNothing);

      reservations.watched.release();
      await tester.pumpAndSettle();

      expect(find.byKey(AsyncSectionKeys.loading), findsNothing);
      expect(
        find.byKey(ReservationDetailKeys.status('tomorrow')),
        findsOneWidget,
      );
    });

    testWidgets('読み込みに失敗すると「読み込めませんでした」と「再試行」が出て、再試行で読み直す', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      final app = await _openDetail(
        tester,
        'tomorrow',
        reservations: reservations,
      );

      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      expect(find.byKey(ReservationDetailKeys.notFound), findsNothing);

      reservations.watched.error = null;
      await app.tap(AsyncSectionKeys.retry);

      expect(
        find.byKey(ReservationDetailKeys.status('tomorrow')),
        findsOneWidget,
      );
    });

    testWidgets('上部のバーの戻るで、マイページに戻る', (tester) async {
      final app = await _openDetail(tester, 'tomorrow');

      await app.tap(AppTopBarKeys.back);

      expect(app.location, AppRoutes.mypage);
    });

    testWidgets('開いたまま開始時刻になると、「予約確定」が「来店済み」に替わる', (tester) async {
      final app = await _openDetail(tester, 'today');

      app.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
      await tester.pump(const Duration(hours: 4));
      await tester.pumpAndSettle();

      expect(
        _textIn(ReservationDetailKeys.status('today'), '来店済み'),
        findsOneWidget,
      );
      expect(
        find.byKey(ReservationDetailKeys.cancelDeadlinePassedNotice('today')),
        findsNothing,
      );
    });

    testWidgets('開いたまま予約日の 0:00 になると、「予約をキャンセルする」が当日の案内に替わる', (
      tester,
    ) async {
      final app = await _openDetail(tester, 'tomorrow');
      expect(
        find.byKey(ReservationDetailKeys.cancel('tomorrow')),
        findsOneWidget,
      );

      app.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
      await tester.pump(const Duration(hours: 10));
      await tester.pumpAndSettle();

      expect(
        find.byKey(ReservationDetailKeys.cancel('tomorrow')),
        findsNothing,
      );
      expect(
        find.byKey(
          ReservationDetailKeys.cancelDeadlinePassedNotice('tomorrow'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('アプリが前面に戻ると、その時点の時刻で描き直す（スリープ中はタイマーが進まない）', (
      tester,
    ) async {
      final app = await _openDetail(tester, 'tomorrow');

      app.clock.current = DateTime.parse('2026-11-13T00:30:00+09:00');
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(
        find.byKey(
          ReservationDetailKeys.cancelDeadlinePassedNotice('tomorrow'),
        ),
        findsOneWidget,
      );
    });
  });

  group('キャンセル受付期限の設定（#112 要件 16・20・21）', () {
    FakeStoreSettingsRepository settingsWith(int hour) =>
        FakeStoreSettingsRepository(
          rules: BookingRules.defaults.copyWith(
            customerCancelDeadlineHour: hour,
          ),
        );

    for (final (hour, text) in [
      (12, '前日 11:59 まで'),
      (15, '前日 14:59 まで'),
      (18, '前日 17:59 まで'),
      (21, '前日 20:59 まで'),
      (24, '前日 23:59 まで'),
    ]) {
      testWidgets('前日$hour時の設定なら、期限の案内は「$text」', (tester) async {
        // 2026-11-20 15:00 の予約。どの設定でも、まだ期限の前。
        await _openDetail(tester, 'later', storeSettings: settingsWith(hour));

        expect(
          find.descendant(
            of: find.byKey(ReservationDetailKeys.deadlineNotice),
            matching: find.text(
              '変更・キャンセルは$textアプリから行えます。それ以降はお電話でご連絡ください。',
              findRichText: true,
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(ReservationDetailKeys.cancel('later')),
          findsOneWidget,
        );
      });
    }

    testWidgets('期限を過ぎた予約（前日12時で、前日の 14:00）は、キャンセルできず、期限を過ぎた案内が出る', (
      tester,
    ) async {
      await _openDetail(tester, 'tomorrow', storeSettings: settingsWith(12));

      expect(
        find.byKey(ReservationDetailKeys.cancel('tomorrow')),
        findsNothing,
      );
      expect(
        _textIn(
          ReservationDetailKeys.cancelDeadlinePassedNotice('tomorrow'),
          'キャンセルの期限を過ぎました。お店へお電話ください',
        ),
        findsOneWidget,
      );
      // 期限の案内は出したまま（いつまでだったかが分かる）。
      expect(
        find.byKey(ReservationDetailKeys.deadlineNotice),
        findsOneWidget,
      );
    });

    testWidgets('開いたまま設定の時刻（前日18時）になると、「予約をキャンセルする」が期限を過ぎた案内に替わる', (
      tester,
    ) async {
      final app = await _openDetail(
        tester,
        'tomorrow',
        storeSettings: settingsWith(18),
      );
      expect(
        find.byKey(ReservationDetailKeys.cancel('tomorrow')),
        findsOneWidget,
      );

      app.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
      await tester.pump(const Duration(hours: 4));
      await tester.pumpAndSettle();

      expect(
        find.byKey(ReservationDetailKeys.cancel('tomorrow')),
        findsNothing,
      );
      expect(
        find.byKey(
          ReservationDetailKeys.cancelDeadlinePassedNotice('tomorrow'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('開いている間にスタッフが設定を変えると、期限の案内とキャンセルの操作が替わる', (
      tester,
    ) async {
      final storeSettings = settingsWith(24);
      await _openDetail(tester, 'tomorrow', storeSettings: storeSettings);
      expect(
        find.byKey(ReservationDetailKeys.cancel('tomorrow')),
        findsOneWidget,
      );

      storeSettings.bookingRules.emit(
        BookingRules.defaults.copyWith(customerCancelDeadlineHour: 12),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(ReservationDetailKeys.cancel('tomorrow')),
        findsNothing,
      );
      expect(
        find.byKey(
          ReservationDetailKeys.cancelDeadlinePassedNotice('tomorrow'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('設定を読めないときは、既定の値で動かず「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.bookingRules.error = Exception('unavailable');
      final app = await _openDetail(
        tester,
        'tomorrow',
        storeSettings: storeSettings,
      );

      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      expect(
        find.byKey(ReservationDetailKeys.cancel('tomorrow')),
        findsNothing,
      );
      expect(find.byKey(ReservationDetailKeys.deadlineNotice), findsNothing);

      storeSettings.bookingRules.error = null;
      await app.tap(AsyncSectionKeys.retry);

      expect(
        find.byKey(ReservationDetailKeys.cancel('tomorrow')),
        findsOneWidget,
      );
    });
  });

  group('キャンセル', () {
    testWidgets('「予約をキャンセルする」で確認のダイアログが出て、「戻る」では何も変わらない', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      final app = await _openDetail(
        tester,
        'tomorrow',
        reservations: reservations,
      );

      await _tapCancel(app, 'tomorrow');

      // D-01: カレンダーのアイコン、題名・本文、内容の箱に日時とメニュー。
      expect(find.byType(CancelReservationDialog), findsOneWidget);
      expect(find.text('この予約をキャンセルしますか？'), findsOneWidget);
      expect(find.text('キャンセル後は元に戻せません。'), findsOneWidget);
      final dialog = tester.widget<AppDialog>(find.byType(AppDialog));
      expect(dialog.tone, AppDialogTone.danger);
      expect(dialog.icon, AppIconGlyph.calendar);
      expect(dialog.details, [
        (label: '日時', value: '11月13日（金）10:00〜'),
        (label: 'メニュー', value: '全身整体'),
      ]);
      expect(find.text('11月13日（金）10:00〜'), findsOneWidget);
      expect(
        _textIn(CancelReservationDialog.confirmKey, 'キャンセルする'),
        findsOneWidget,
      );
      expect(_textIn(CancelReservationDialog.backKey, '戻る'), findsOneWidget);

      await app.tap(CancelReservationDialog.backKey);

      expect(find.byType(CancelReservationDialog), findsNothing);
      expect(reservations.cancelCalls, isEmpty);
      expect(
        find.byKey(ReservationDetailKeys.cancel('tomorrow')),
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
      final app = await _openDetail(
        tester,
        'tomorrow',
        reservations: reservations,
      );

      await _tapCancel(app, 'tomorrow');
      await app.tap(CancelReservationDialog.confirmKey);

      expect(reservations.cancelCalls, [
        (reservationId: 'tomorrow', cancelledBy: CancelledBy.customer),
      ]);
      expect(app.location, AppRoutes.reservationDetail('tomorrow'));
      expect(find.text('キャンセルしました'), findsOneWidget);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
      // キャンセルした予約は「キャンセル」になり、キャンセルの操作と期限の案内は消える。
      expect(
        _textIn(ReservationDetailKeys.status('tomorrow'), 'キャンセル'),
        findsOneWidget,
      );
      expect(
        find.byKey(ReservationDetailKeys.cancel('tomorrow')),
        findsNothing,
      );
      expect(find.byKey(ReservationDetailKeys.deadlineNotice), findsNothing);
    });

    testWidgets('処理中は「予約をキャンセルする」を押せず、進行表示を出す', (tester) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..cancelGate = Completer<void>();
      final app = await _openDetail(
        tester,
        'tomorrow',
        reservations: reservations,
      );

      await _tapCancel(app, 'tomorrow');
      // 進行表示が回り続けるので、pumpAndSettle は使わない。
      await tester.tap(find.byKey(CancelReservationDialog.confirmKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byKey(ReservationDetailKeys.cancelling('tomorrow')),
        findsOneWidget,
      );
      expect(_cancelButton(tester, 'tomorrow').onPressed, isNull);

      // 処理中に押しても、ダイアログは出ず、もう一度キャンセルしない。
      await tester.tap(
        find.byKey(ReservationDetailKeys.cancel('tomorrow')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(find.byType(CancelReservationDialog), findsNothing);

      reservations.cancelGate!.complete();
      await tester.pumpAndSettle();

      expect(reservations.cancelCalls, hasLength(1));
      expect(
        find.byKey(ReservationDetailKeys.cancelling('tomorrow')),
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
        final app = await _openDetail(
          tester,
          'tomorrow',
          reservations: reservations,
        );

        await _tapCancel(app, 'tomorrow');
        await app.tap(CancelReservationDialog.confirmKey);

        expect(app.location, AppRoutes.reservationDetail('tomorrow'));
        expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
        expect(
          find.text('保存できませんでした。通信状況を確認して、もう一度お試しください'),
          findsOneWidget,
        );
        expect(find.text('キャンセルしました'), findsNothing);
        expect(
          _textIn(ReservationDetailKeys.status('tomorrow'), '予約確定'),
          findsOneWidget,
        );
        // もう一度押せる。
        expect(_cancelButton(tester, 'tomorrow').onPressed, isNotNull);
        expect(app.logger.errors, isNotEmpty);
      });
    }

    // いまの Flutter では、Navigator がダイアログを開くときに次の描画まで入力を
    // 受け付けないので、画面のガード（_cancelInProgress）がなくても通る。ガードは
    // 念のためのもので、このテストは、ダイアログが 1 つだけ開くことを確かめる。
    testWidgets('「予約をキャンセルする」をダイアログが出る前に二度押しても、確認のダイアログは 1 つだけ', (
      tester,
    ) async {
      final app = await _openDetail(tester, 'tomorrow');

      final cancel = find.byKey(ReservationDetailKeys.cancel('tomorrow'));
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
      final app = await _openDetail(
        tester,
        'later',
        reservations: reservations,
      );

      await _tapCancel(app, 'later');
      await app.tap(CancelReservationDialog.confirmKey);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      // 失敗の表示が消えるのを待つ。
      ScaffoldMessenger.of(
        tester.element(find.byType(ReservationDetailPage)),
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
        find.byKey(ReservationDetailKeys.cancelDeadlinePassedNotice('later')),
        findsOneWidget,
      );
    });

    testWidgets('確認の間にスタッフがキャンセルしていたら、「キャンセルしました」を出さず、失敗として出す', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      final app = await _openDetail(
        tester,
        'tomorrow',
        reservations: reservations,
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
        _textIn(ReservationDetailKeys.status('tomorrow'), 'キャンセル'),
        findsOneWidget,
      );
    });

    testWidgets('予約日の 0:00 の直前にルールに拒否されたら、ログイン画面に戻さず「保存できませんでした。…」を出す', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..nextCancelError = const WriteSessionExpiredException();
      final app = await _openDetail(
        tester,
        'tomorrow',
        reservations: reservations,
        // 明日 10:00 の予約の期限（明日の 0:00）の 30 秒前。
        now: DateTime.parse('2026-11-12T23:59:30+09:00'),
      );

      await _tapCancel(app, 'tomorrow');
      await app.tap(CancelReservationDialog.confirmKey);

      expect(app.location, AppRoutes.reservationDetail('tomorrow'));
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(app.auth.currentUser, isNotNull);
    });

    testWidgets('認証の失効では、D-11 のダイアログを出し、ボタンでログアウトしてログイン画面に移る（要件 63）', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      )..nextCancelError = const WriteSessionExpiredException();
      final app = await _openDetail(
        tester,
        'tomorrow',
        reservations: reservations,
      );

      await _tapCancel(app, 'tomorrow');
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
        final app = await _openDetail(
          tester,
          'tomorrow',
          reservations: reservations,
        );

        await _tapCancel(app, 'tomorrow');
        await tester.tap(find.byKey(CancelReservationDialog.confirmKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await app.tap(AppTabKeys.customerHome);
        expect(app.location, AppRoutes.home);
        reservations
          ..nextCancelError = const WriteSessionExpiredException()
          ..cancelGate!.complete();
        await tester.pumpAndSettle();

        expect(app.location, AppRoutes.home);
        await acceptSessionExpired(app);

        expect(app.auth.calls, contains('signOut'));
        expect(app.location, AppRoutes.login);
      },
    );

    testWidgets('確認のダイアログを開いている間に予約日の 0:00 を過ぎたら、キャンセルせずに当日の案内に替える', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      final app = await _openDetail(
        tester,
        'tomorrow',
        reservations: reservations,
      );

      await _tapCancel(app, 'tomorrow');
      app.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
      await app.tap(CancelReservationDialog.confirmKey);

      expect(reservations.cancelCalls, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      expect(
        find.byKey(
          ReservationDetailKeys.cancelDeadlinePassedNotice('tomorrow'),
        ),
        findsOneWidget,
      );
    });
  });
}
