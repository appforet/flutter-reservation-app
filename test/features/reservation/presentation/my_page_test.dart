import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/my_page_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_tab_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/my_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_detail_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_profile_repository.dart';
import '../../../support/fake_reservation_repository.dart';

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

/// すべての行を一度に出せる、縦に長い画面。
const _tallScreen = Size(390, 2000);

/// お客さんでログインして、マイページを開く。
Future<AppHarness> _openMyPage(
  WidgetTester tester, {
  FakeReservationRepository? reservations,
  FakeProfileRepository? profiles,
  AuthUser user = _customer,
  bool settle = true,
  Size size = _tallScreen,
}) async {
  final app = await AppHarness.pump(
    tester,
    size: size,
    auth: FakeAuthRepository(signedInUser: user),
    profiles: profiles,
    reservations:
        reservations ??
        FakeReservationRepository(reservations: _sampleReservations()),
    now: _now,
    // 最初に開くホームも予約を読むので、読み込み中のまま止めているときは待たない。
    settle: settle,
  );
  app.router.go(AppRoutes.mypage);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    // ログインの直後にホームを出さずにマイページを開くので、プロフィールの購読の
    // 最初の値をもう 1 回描いて出す。
    await tester.pump();
  }
  return app;
}

Finder _textIn(Key key, String text) => find.descendant(
  of: find.byKey(key),
  matching: find.text(text),
  matchRoot: true,
);

/// [key] の部品の上の端の位置。
double _top(WidgetTester tester, Key key) =>
    tester.getTopLeft(find.byKey(key)).dy;

/// [ids] の行を、上から順に並べたもの。
List<String> _rowOrder(WidgetTester tester, List<String> ids) => [...ids]
  ..sort(
    (a, b) => _top(
      tester,
      MyPageKeys.row(a),
    ).compareTo(_top(tester, MyPageKeys.row(b))),
  );

/// [id] の行が、「予約履歴」の見出しより下にあるか。
bool _isInHistory(WidgetTester tester, String id) =>
    _top(tester, MyPageKeys.row(id)) > _top(tester, MyPageKeys.pastHeading);

void main() {
  group('表示', () {
    testWidgets('上部のバーに「マイページ」、お名前のカードに「〜 様」が出る', (
      tester,
    ) async {
      await _openMyPage(tester);

      expect(
        find.descendant(
          of: find.byType(AppTopBar),
          matching: find.text('マイページ'),
        ),
        findsOneWidget,
      );
      // お名前はプロフィールの姓と名から作る（#134 要件 4・10）。
      expect(_textIn(MyPageKeys.name, 'ゲスト　A1B2 様'), findsOneWidget);
      // アバターは、デザイン案の線のアイコン（人）。
      expect(
        tester.widget<AppIcon>(find.byKey(MyPageKeys.avatarIcon)).glyph,
        AppIconGlyph.person,
      );
    });

    testWidgets('この Spec より前に作ったアカウントは、表示名を姓にしたお名前を出す', (
      tester,
    ) async {
      await _openMyPage(
        tester,
        user: const AuthUser(
          uid: 'customer-1',
          isAnonymous: false,
          displayName: '山田 花子',
        ),
      );

      expect(_textIn(MyPageKeys.name, '山田 花子 様'), findsOneWidget);
    });

    testWidgets('作ったあとにプロフィールのドキュメントがなくなったら、お名前の行を失敗の表示にし、作り直さない', (
      tester,
    ) async {
      final app = await _openMyPage(tester);

      app.profiles.deleteProfile(_customer.uid);
      await tester.pumpAndSettle();

      expect(find.byKey(MyPageKeys.name), findsNothing);
      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      // ご予約中・予約履歴は、そのまま出る。
      expect(find.byKey(MyPageKeys.upcomingHeading), findsOneWidget);
      expect(app.profiles.created, [_customer.uid]);
      expect(app.profiles.profileOf(_customer.uid), isNull);
    });

    group('会員番号と来店の回数（#134 要件 7・33・34）', () {
      testWidgets('お名前の下に「会員番号 000123・来店 2 回」を 1 行で出す（キャンセル済みとこれからの予約は数えない）', (
        tester,
      ) async {
        await _openMyPage(
          tester,
          profiles: FakeProfileRepository()..nextMemberNumber = 123,
        );

        // 来店済みは past-booked と started の 2 件。キャンセル済みの 2 件と、
        // これからの 3 件は数えない。
        expect(
          _textIn(MyPageKeys.memberLine, '会員番号 000123・来店 2 回'),
          findsOneWidget,
        );
        expect(
          _top(tester, MyPageKeys.memberLine),
          greaterThan(_top(tester, MyPageKeys.name)),
        );
      });

      testWidgets('来店済みの予約がないときも「来店 0 回」と出す', (tester) async {
        await _openMyPage(
          tester,
          reservations: FakeReservationRepository(),
        );

        expect(
          _textIn(MyPageKeys.memberLine, '会員番号 000001・来店 0 回'),
          findsOneWidget,
        );
      });

      testWidgets('開いたまま予約の時刻を過ぎると、回数が 1 つ増える（開始時刻ちょうどは数える）', (
        tester,
      ) async {
        final app = await _openMyPage(tester);
        expect(
          _textIn(MyPageKeys.memberLine, '会員番号 000001・来店 2 回'),
          findsOneWidget,
        );

        // 今日 18:00 の予約の開始時刻になる。
        app.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
        await tester.pump(const Duration(hours: 4));
        await tester.pumpAndSettle();

        expect(
          _textIn(MyPageKeys.memberLine, '会員番号 000001・来店 3 回'),
          findsOneWidget,
        );
      });

      testWidgets('予約が読めないときは「会員番号 000001」だけを出し、予約の欄は失敗の表示のまま', (
        tester,
      ) async {
        final reservations = FakeReservationRepository(
          reservations: _sampleReservations(),
        );
        reservations.watched.error = Exception('unavailable');
        await _openMyPage(tester, reservations: reservations);

        expect(
          _textIn(MyPageKeys.memberLine, '会員番号 000001'),
          findsOneWidget,
        );
        expect(find.textContaining('来店'), findsNothing);
        expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      });

      testWidgets('回数が出たあとに予約が読めなくなると「会員番号 000001」だけになり、予約の欄は失敗の表示になる', (
        tester,
      ) async {
        final reservations = FakeReservationRepository(
          reservations: _sampleReservations(),
        );
        await _openMyPage(tester, reservations: reservations);
        expect(
          _textIn(MyPageKeys.memberLine, '会員番号 000001・来店 2 回'),
          findsOneWidget,
        );

        // 前の値が残ったままの失敗でも、回数は出さない（`AsyncSection.showsData`）。
        reservations.watched.emitError(Exception('unavailable'));
        await tester.pumpAndSettle();

        expect(
          _textIn(MyPageKeys.memberLine, '会員番号 000001'),
          findsOneWidget,
        );
        expect(find.textContaining('来店'), findsNothing);
        expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      });

      testWidgets('予約の読み込み中は「会員番号 000001」だけを出す', (tester) async {
        final reservations = FakeReservationRepository(
          reservations: _sampleReservations(),
        );
        reservations.watched.hold = true;
        await _openMyPage(tester, reservations: reservations, settle: false);

        expect(
          _textIn(MyPageKeys.memberLine, '会員番号 000001'),
          findsOneWidget,
        );

        reservations.watched.release();
        await tester.pumpAndSettle();

        expect(
          _textIn(MyPageKeys.memberLine, '会員番号 000001・来店 2 回'),
          findsOneWidget,
        );
      });

      testWidgets('プロフィールが読めないときは、会員番号の行を出さない', (tester) async {
        final app = await _openMyPage(tester);

        app.profiles.deleteProfile(_customer.uid);
        await tester.pumpAndSettle();

        expect(find.byKey(MyPageKeys.memberLine), findsNothing);
        expect(find.textContaining('会員番号'), findsNothing);
        // ご予約中・予約履歴は、そのまま出る。
        expect(find.byKey(MyPageKeys.upcomingHeading), findsOneWidget);
      });
    });

    testWidgets('「ご予約中」にこれからの予約（近い順）、「予約履歴」に来店済みとキャンセル済み（新しい順）が分かれて出る', (
      tester,
    ) async {
      await _openMyPage(tester);

      expect(
        _textIn(MyPageKeys.upcomingHeading, 'ご予約中'),
        findsOneWidget,
      );
      expect(_textIn(MyPageKeys.pastHeading, '予約履歴'), findsOneWidget);

      const upcoming = ['today', 'tomorrow', 'later'];
      const history = [
        'cancelled-by-staff',
        'started',
        'cancelled-by-customer',
        'past-booked',
      ];
      expect(_rowOrder(tester, [...upcoming, ...history]), [
        ...upcoming,
        ...history,
      ]);
      for (final id in upcoming) {
        expect(_isInHistory(tester, id), isFalse, reason: id);
      }
      for (final id in history) {
        expect(_isInHistory(tester, id), isTrue, reason: id);
      }
    });

    testWidgets('「ご予約中」のカードに、日付の札（月・日・曜日）・時刻・メニューと所要時間が出る', (
      tester,
    ) async {
      await _openMyPage(tester);

      final tomorrow = MyPageKeys.row('tomorrow');
      expect(_textIn(tomorrow, '11月'), findsOneWidget);
      expect(_textIn(tomorrow, '13'), findsOneWidget);
      expect(_textIn(tomorrow, '金'), findsOneWidget);
      expect(_textIn(tomorrow, '10:00〜11:00'), findsOneWidget);
      expect(_textIn(tomorrow, '全身整体（60分）'), findsOneWidget);
      // 「ご予約中」のカードには、状態の印を出さない（デザイン案のとおり）。
      expect(find.byKey(MyPageKeys.status('tomorrow')), findsNothing);
    });

    testWidgets('予約履歴の行に日時・メニューと、「来店済み」「キャンセル」の印が出る', (
      tester,
    ) async {
      await _openMyPage(tester);

      final pastBooked = MyPageKeys.row('past-booked');
      expect(_textIn(pastBooked, '2026.11.03（火）16:00'), findsOneWidget);
      expect(_textIn(pastBooked, '肩・首集中ケア 30分'), findsOneWidget);
      // 開始時刻を過ぎた予約済みの予約は「来店済み」（データは予約済みのまま）。
      expect(
        _textIn(MyPageKeys.status('past-booked'), '来店済み'),
        findsOneWidget,
      );
      expect(_textIn(MyPageKeys.status('started'), '来店済み'), findsOneWidget);
      // キャンセル済みは、誰がキャンセルしたかによらず「キャンセル」。
      for (final id in ['cancelled-by-customer', 'cancelled-by-staff']) {
        expect(_textIn(MyPageKeys.status(id), 'キャンセル'), findsOneWidget);
      }
    });

    testWidgets('予約履歴の状態の印は、行の上下の中央ではなく、右上に置く', (tester) async {
      await _openMyPage(tester);

      final row = tester.getRect(find.byKey(MyPageKeys.row('past-booked')));
      final badge = tester.getRect(
        find.byKey(MyPageKeys.status('past-booked')),
      );
      final when = tester.getRect(
        _textIn(MyPageKeys.row('past-booked'), '2026.11.03（火）16:00'),
      );
      // 上は日時の行とそろい、右は行の余白の内側の端にそろう。
      expect(badge.top, when.top);
      expect(badge.right, row.right - MyPageSizes.historyRowPadding.right);
      expect(badge.center.dy, lessThan(row.center.dy));
    });

    testWidgets('設定・お知らせ・よくある質問・お問い合わせ・浮いた「予約する」ボタンは置かない', (
      tester,
    ) async {
      await _openMyPage(tester);

      // 押しても何も起きない行は残さない（#134 要件 2）。
      for (final text in ['設定', 'お知らせ', 'よくある質問', 'お問い合わせ']) {
        expect(find.textContaining(text), findsNothing, reason: text);
      }
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('「プロフィール編集」の行を、予約の欄とログアウトのあいだに出し、押すとプロフィール編集に進む', (
      tester,
    ) async {
      final app = await _openMyPage(tester);

      final row = find.byKey(MyPageKeys.profileEdit);
      expect(
        find.descendant(of: row, matching: find.text('プロフィール編集')),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(row).dy,
        lessThan(tester.getTopLeft(find.byKey(MyPageKeys.logout)).dy),
      );

      await app.tap(MyPageKeys.profileEdit);
      expect(app.location, AppRoutes.mypageProfile);
    });

    testWidgets('これからの予約がないとき「ご予約中の予約はありません」と「予約する」が出て、「予約する」でメニュー選択に移る', (
      tester,
    ) async {
      final app = await _openMyPage(
        tester,
        reservations: FakeReservationRepository(),
      );

      expect(
        _textIn(MyPageKeys.empty, 'ご予約中の予約はありません'),
        findsOneWidget,
      );
      expect(_textIn(MyPageKeys.reserveButton, '予約する'), findsOneWidget);
      // 予約履歴がないときは、見出しごと出さない。
      expect(find.byKey(MyPageKeys.pastHeading), findsNothing);

      await app.tap(MyPageKeys.reserveButton);

      expect(app.location, AppRoutes.reserve);
    });

    testWidgets('読み込み中は、予約の部分に進行表示を出し、お名前とログアウトは出す', (tester) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.hold = true;
      await _openMyPage(tester, reservations: reservations, settle: false);

      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
      expect(find.byKey(MyPageKeys.upcomingHeading), findsNothing);
      expect(find.byKey(MyPageKeys.name), findsOneWidget);
      expect(find.byKey(MyPageKeys.logout), findsOneWidget);

      reservations.watched.release();
      await tester.pumpAndSettle();

      expect(find.byKey(AsyncSectionKeys.loading), findsNothing);
      expect(find.byKey(MyPageKeys.upcomingHeading), findsOneWidget);
    });

    testWidgets('読み込みに失敗すると「読み込めませんでした」と「再試行」が出て、再試行で読み直す', (
      tester,
    ) async {
      final reservations = FakeReservationRepository(
        reservations: _sampleReservations(),
      );
      reservations.watched.error = Exception('unavailable');
      final app = await _openMyPage(tester, reservations: reservations);

      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      expect(find.text('読み込めませんでした'), findsOneWidget);
      expect(find.byKey(MyPageKeys.upcomingHeading), findsNothing);
      expect(find.byKey(MyPageKeys.logout), findsOneWidget);

      reservations.watched.error = null;
      await app.tap(AsyncSectionKeys.retry);

      expect(find.byKey(AsyncSectionKeys.failed), findsNothing);
      expect(find.byKey(MyPageKeys.upcomingHeading), findsOneWidget);
    });

    testWidgets('ログイン中のお客さんの予約を購読する', (tester) async {
      final reservations = FakeReservationRepository();
      await _openMyPage(tester, reservations: reservations);

      expect(reservations.watchedCustomerUids, contains(_customer.uid));
    });

    testWidgets('開いたまま開始時刻になると、その予約は予約履歴に「来店済み」で移る', (tester) async {
      final app = await _openMyPage(tester);
      expect(_isInHistory(tester, 'today'), isFalse);

      // 今日 18:00 の予約の開始時刻になる（ちょうどは来店済み）。
      app.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
      await tester.pump(const Duration(hours: 4));
      await tester.pumpAndSettle();

      expect(_isInHistory(tester, 'today'), isTrue);
      expect(_textIn(MyPageKeys.status('today'), '来店済み'), findsOneWidget);
    });

    testWidgets('タイマーが時計より少し早く鳴っても、仕掛け直して、開始時刻に予約履歴へ移す', (
      tester,
    ) async {
      final app = await _openMyPage(tester);

      // 時計がまだ 18:00 の 1 ミリ秒前のときに、18:00 のタイマーが鳴る。
      app.clock.current = DateTime.parse(
        '2026-11-12T18:00:00+09:00',
      ).subtract(const Duration(milliseconds: 1));
      await tester.pump(const Duration(hours: 4));
      expect(_isInHistory(tester, 'today'), isFalse);

      app.clock.current = DateTime.parse('2026-11-12T18:00:00+09:00');
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();

      expect(_isInHistory(tester, 'today'), isTrue);
    });

    testWidgets('アプリが前面に戻ると、その時点の時刻で分け直す（スリープ中はタイマーが進まない）', (
      tester,
    ) async {
      final app = await _openMyPage(tester);

      // タイマーは鳴らさずに、時計だけが 18:00 を過ぎる。
      app.clock.current = DateTime.parse('2026-11-12T18:30:00+09:00');
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(_isInHistory(tester, 'today'), isTrue);
    });
  });

  group('移動', () {
    for (final id in ['tomorrow', 'past-booked']) {
      testWidgets('$id の行を押すと、その予約の予約詳細が開き、下のタブは「マイページ」のまま', (
        tester,
      ) async {
        final app = await _openMyPage(tester);

        await app.tap(MyPageKeys.row(id));

        expect(app.location, AppRoutes.reservationDetail(id));
        expect(find.byType(ReservationDetailPage), findsOneWidget);
        final bar = tester.widget<AppTabBar>(find.byType(AppTabBar));
        expect(bar.selectedIndex, 3);
      });
    }

    testWidgets('下部タブの「マイページ」から開ける', (tester) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
        reservations: FakeReservationRepository(
          reservations: _sampleReservations(),
        ),
        now: _now,
      );

      await app.tap(AppTabKeys.customerMypage);

      expect(app.location, AppRoutes.mypage);
      expect(find.byType(MyPage), findsOneWidget);
    });
  });

  group('ログアウト（要件 14）', () {
    testWidgets('匿名のお客さんは、確認の「ログアウト」でログアウトし、ようこそに戻る', (tester) async {
      final app = await _openMyPage(tester);

      await app.tap(MyPageKeys.logout);
      expect(find.byType(LogoutDialog), findsOneWidget);
      await app.tap(LogoutDialog.confirmKey);

      expect(app.auth.calls.last, 'signOut');
      expect(app.location, AppRoutes.welcome);
    });

    testWidgets('ログアウトの行を続けて 2 回押しても、確認は 1 枚だけ出る', (tester) async {
      await _openMyPage(tester);

      // 同じ 1 コマの中で 2 回押されたとき（確認が描かれて下の画面が押せなくなる前）。
      // 画面を通した押下では、2 回目が確認の後ろの画面に当たらないので、押したときの
      // 処理を直接 2 回呼ぶ。
      tester.widget<InkWell>(find.byKey(MyPageKeys.logout)).onTap!();
      tester.widget<InkWell>(find.byKey(MyPageKeys.logout)).onTap!();
      await tester.pumpAndSettle();

      expect(find.byType(LogoutDialog), findsOneWidget);
    });

    testWidgets('確認で「戻る」を押すと、ログアウトしない', (tester) async {
      final app = await _openMyPage(tester);

      await app.tap(MyPageKeys.logout);
      await app.tap(LogoutDialog.cancelKey);

      expect(app.auth.calls, isNot(contains('signOut')));
      expect(app.location, AppRoutes.mypage);
    });

    testWidgets('メールアドレスで登録したお客さんにも確認を出し、「ログアウト」でログアウトする', (
      tester,
    ) async {
      final app = await _openMyPage(
        tester,
        user: const AuthUser(
          uid: 'customer-1',
          isAnonymous: false,
          email: 'c@example.com',
          displayName: '山田 花子',
        ),
      );

      await app.tap(MyPageKeys.logout);
      expect(find.byType(LogoutDialog), findsOneWidget);
      expect(find.text('次回はメールアドレスとパスワードでログインします。'), findsOneWidget);
      expect(app.auth.calls, isNot(contains('signOut')));
      await app.tap(LogoutDialog.confirmKey);

      expect(find.byType(LogoutDialog), findsNothing);
      expect(app.location, AppRoutes.welcome);
    });
  });
}
