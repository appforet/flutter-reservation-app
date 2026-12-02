// README のスクリーンショット（docs/screenshots/）を撮る。撮り直しは make screenshots。
//
// テストの偽物のリポジトリでアプリを起動し、スマホの画面（390×844）を 2 倍の解像度で
// 画像にする。シミュレータ・エミュレータ・ネットは使わない。
// 画面の確かめではないので test/ には置かず、make test・CI では実行しない
// （Mac と Linux で文字の描かれ方が違い、画像を比べると失敗するため）。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/domain/demo_staff_account.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_page.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';

import '../../test/support/app_harness.dart';
import '../../test/support/fake_auth_repository.dart';
import '../../test/support/fake_availability_repository.dart';
import '../../test/support/fake_profile_repository.dart';
import '../../test/support/fake_reservation_repository.dart';
import '../../test/support/golden_support.dart';

/// 登録済みのお客さん（登録ではメールアドレスが必須なので、メールアドレスを持つ）。
const _customer = AuthUser(
  uid: 'c1',
  isAnonymous: false,
  email: 'hanako@example.com',
  displayName: '山田 花子',
);
const _staff = AuthUser(
  uid: 'demo-staff',
  isAnonymous: false,
  email: DemoStaffAccount.email,
);
const _profile = CustomerProfile(
  memberNumber: 12,
  fields: ProfileFields(
    lastName: '山田',
    firstName: '花子',
    lastNameKana: 'ヤマダ',
    firstNameKana: 'ハナコ',
    phoneNumber: '09012345678',
    birthDate: JstDate(1990, 4, 15),
    bodyNote: 'デスクワークで肩こりがひどいです。',
  ),
);

/// 日本時間 2026-11-12（木）9:00。
final DateTime _now = DateTime.parse('2026-11-12T09:00:00+09:00');

Reservation _r(
  String id,
  String startAt, {
  String menuName = '全身整体',
  int durationMinutes = 60,
  int priceYen = 6000,
  ReservationStatus status = ReservationStatus.booked,
  CancelledBy? cancelledBy,
  String customerName = '山田 花子',
}) => Reservation(
  id: id,
  menuName: menuName,
  durationMinutes: durationMinutes,
  priceYen: priceYen,
  startAt: DateTime.parse(startAt),
  status: status,
  cancelledBy: cancelledBy,
  customerName: customerName,
);

/// スタッフが見る、ほかのお客さんを含む予約。
List<Reservation> _allReservations() => [
  _r('t1', '2026-11-12T10:00:00+09:00', customerName: '佐藤 健'),
  _r(
    't2',
    '2026-11-12T13:00:00+09:00',
    menuName: '肩・首集中ケア',
    durationMinutes: 30,
    priceYen: 3500,
    customerName: '鈴木 美咲',
  ),
  _r(
    't3',
    '2026-11-12T16:00:00+09:00',
    durationMinutes: 90,
    priceYen: 8500,
    customerName: '高橋 誠',
  ),
  _r('f1', '2026-11-13T15:00:00+09:00', customerName: '田中 優子'),
  ..._myReservations(),
];

/// お客さん（山田 花子）の予約。
List<Reservation> _myReservations() => [
  _r('mine', '2026-11-14T11:00:00+09:00'),
  _r(
    'cancelled',
    '2026-11-05T11:00:00+09:00',
    status: ReservationStatus.cancelled,
    cancelledBy: CancelledBy.customer,
  ),
  _r(
    'past',
    '2026-10-29T16:00:00+09:00',
    menuName: '肩・首集中ケア',
    durationMinutes: 30,
    priceYen: 3500,
  ),
];

/// 予約確定の予約が占める 30 分ごとの記録。
List<OccupiedSlot> _slots() => [
  for (final r in _allReservations())
    if (r.status == ReservationStatus.booked)
      for (var m = 0; m < r.durationMinutes; m += 30)
        OccupiedSlot(
          startAt: r.startAt.add(Duration(minutes: m)),
          reservationId: r.id,
        ),
];

const _friday = JstDate(2026, 11, 13);
const _eleven = JstTime(11, 0);

Future<AppHarness> _pump(WidgetTester tester, {AuthUser? user}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: user),
    profiles: FakeProfileRepository(profiles: {'c1': _profile}),
    reservations: FakeReservationRepository(
      reservations: user == _staff ? _allReservations() : _myReservations(),
    ),
    availability: FakeAvailabilityRepository(slots: _slots()),
    now: _now,
  );
  // スマホ（390×844）を 2 倍の解像度で撮る。
  tester.view
    ..physicalSize = const Size(780, 1688)
    ..devicePixelRatio = 2;
  await tester.pumpAndSettle();
  return app;
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  await expectLater(
    find.byType(App),
    matchesGoldenFile('../../docs/screenshots/$name.png'),
  );
}

/// flutter test は影をぼかさずに描くので、実機と同じに描く（本体の中で戻す）。
void _testWidgets(String name, Future<void> Function(WidgetTester) body) =>
    testWidgets(name, (tester) async {
      debugDisableShadows = false;
      WidgetsApp.debugAllowBannerOverride = false;
      try {
        await body(tester);
      } finally {
        debugDisableShadows = true;
        WidgetsApp.debugAllowBannerOverride = true;
      }
    });

void main() {
  setUpAll(loadBundledFonts);

  group('ログインしていない人', () {
    _testWidgets('ようこそ', (tester) async {
      await _pump(tester);
      await _shot(tester, 'guest-welcome');
    });
    _testWidgets('ログイン', (tester) async {
      final app = await _pump(tester);
      await app.open(AppRoutes.login);
      await _shot(tester, 'guest-login');
    });
    _testWidgets('アカウント登録', (tester) async {
      final app = await _pump(tester);
      await app.open(AppRoutes.signup);
      await _shot(tester, 'guest-signup');
    });
    _testWidgets('お店の情報', (tester) async {
      final app = await _pump(tester);
      await app.open(AppRoutes.welcomeShop);
      await _shot(tester, 'guest-shop');
    });
  });

  group('お客さん', () {
    _testWidgets('ホーム', (tester) async {
      await _pump(tester, user: _customer);
      await _shot(tester, 'customer-home');
    });
    _testWidgets('予約の流れ', (tester) async {
      final app = await _pump(tester, user: _customer);
      await app.open(AppRoutes.reserve);
      await app.tap(MenuSelectionKeys.card('zenshin-60'));
      await _shot(tester, 'customer-menu');
      await app.tap(MenuSelectionKeys.next);
      await app.tap(WeekTableKeys.cell(_friday, _eleven));
      // 枠を押すと表がその枠までスクロールするので、日付の見出しが見える先頭に戻す。
      for (final e in find.byType(Scrollable).evaluate()) {
        final position =
            ((e as StatefulElement).state as ScrollableState).position;
        if (position.axis == Axis.vertical) position.jumpTo(0);
      }
      await _shot(tester, 'customer-datetime');
      await app.tap(DatetimeSelectionKeys.next);
      await _shot(tester, 'customer-confirm');
      await app.tap(ReservationConfirmKeys.confirmButton);
      await _shot(tester, 'customer-complete');
    });
    _testWidgets('マイページ', (tester) async {
      final app = await _pump(tester, user: _customer);
      await app.open(AppRoutes.mypage);
      await _shot(tester, 'customer-mypage');
    });
    _testWidgets('予約詳細', (tester) async {
      final app = await _pump(tester, user: _customer);
      await app.open(AppRoutes.reservationDetail('mine'));
      await _shot(tester, 'customer-reservation-detail');
    });
    _testWidgets('プロフィール編集', (tester) async {
      final app = await _pump(tester, user: _customer);
      await app.open(AppRoutes.mypageProfile);
      await _shot(tester, 'customer-profile');
    });
  });

  group('スタッフ', () {
    _testWidgets('管理者のホーム', (tester) async {
      await _pump(tester, user: _staff);
      await _shot(tester, 'staff-home');
    });
    _testWidgets('予約一覧', (tester) async {
      final app = await _pump(tester, user: _staff);
      await app.open(AppRoutes.staffReservations);
      await _shot(tester, 'staff-reservations');
    });
    _testWidgets('営業時間・予約枠', (tester) async {
      final app = await _pump(tester, user: _staff);
      await app.open(AppRoutes.staffSchedule);
      await _shot(tester, 'staff-schedule');
    });
    _testWidgets('メニュー管理', (tester) async {
      final app = await _pump(tester, user: _staff);
      await app.open(AppRoutes.staffMenus);
      await _shot(tester, 'staff-menus');
    });
  });
}
