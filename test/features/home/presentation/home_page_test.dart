import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_logo.dart';
import 'package:reservation_app/core/widgets/app_tab_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/home/presentation/shop_page.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_placeholder.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_detail_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_availability_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fake_profile_repository.dart';
import '../../../support/fake_reservation_repository.dart';
import '../../../support/fake_store_settings_repository.dart';

const _customer = AuthUser(
  uid: 'c1',
  isAnonymous: false,
  displayName: '山田 花子',
);

const _customerProfile = CustomerProfile(
  memberNumber: 1,
  fields: ProfileFields(lastName: '山田', firstName: '花子'),
);

// 既定の今は 2026-11-12（木）9:00（日本時間）。営業時間は 10:00〜19:00。
const _today = JstDate(2026, 11, 12);

DateTime _at(JstDate date, int hour, [int minute = 0]) =>
    date.at(JstTime(hour, minute));

Reservation _reservation(
  String id,
  DateTime startAt, {
  ReservationStatus status = ReservationStatus.booked,
}) => Reservation(
  id: id,
  menuName: '全身整体',
  durationMinutes: 60,
  priceYen: 6000,
  startAt: startAt,
  status: status,
);

/// お客さんとしてログインした状態でアプリを起動する（最初の画面はホーム）。
Future<AppHarness> _openHome(
  WidgetTester tester, {
  AuthUser customer = _customer,
  FakeProfileRepository? profiles,
  FakeMenuRepository? menus,
  FakeStoreSettingsRepository? storeSettings,
  FakeAvailabilityRepository? availability,
  FakeReservationRepository? reservations,
  DateTime? now,
  Finder? waitFor,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: customer),
    profiles:
        profiles ?? FakeProfileRepository(profiles: {'c1': _customerProfile}),
    menus: menus,
    storeSettings: storeSettings,
    availability: availability,
    reservations: reservations,
    now: now,
    settle: waitFor == null,
  );
  if (waitFor != null) {
    // 読み込み中のまま止めている部分の進行表示が回り続けるので、pumpAndSettle は
    // 使えない。ほかの部分の値が届いて [waitFor] が出るまで描き直す。
    await _pumpUntil(tester, waitFor);
  }
  return app;
}

/// [finder] が出るまで描き直す。出なければ失敗にする。
Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100; i++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 100));
  }
  fail('出るのを待ちましたが、出ませんでした: $finder');
}

Finder _inSection(Key section, Finder matching) =>
    find.descendant(of: find.byKey(section), matching: matching);

Finder _textIn(Key section, String text) =>
    _inSection(section, find.text(text));

void main() {
  group('並びと文言', () {
    testWidgets('上から、あいさつとお名前・次回のご予約・予約する・メニュー・お店の情報の順に並ぶ', (
      tester,
    ) async {
      final app = await _openHome(
        tester,
        reservations: FakeReservationRepository(
          reservations: [_reservation('r1', _at(_today.addDays(12), 12))],
        ),
      );

      expect(app.location, '/home');
      final ys = [
        for (final finder in [
          find.byKey(HomeKeys.customerName),
          find.byKey(HomeKeys.nextReservation),
          find.byKey(HomeKeys.reserve),
          find.byKey(HomeKeys.menuSection),
          find.byKey(HomeKeys.shopInfo),
        ])
          tester.getTopLeft(finder).dy,
      ];
      expect(ys, orderedEquals([...ys]..sort()));
    });

    testWidgets('上部にロゴと店名を出す', (tester) async {
      await _openHome(tester);

      expect(find.byType(AppLogo), findsOneWidget);
      expect(find.text('ななかまど整体'), findsOneWidget);
    });

    testWidgets('あいさつと、ログイン中のお客さんのお名前（プロフィールの姓と名）を出す', (tester) async {
      await _openHome(
        tester,
        // 表示名ではなく、プロフィールから出す（#134 要件 4）。
        customer: const AuthUser(
          uid: 'c1',
          isAnonymous: false,
          displayName: '前の表示名',
        ),
      );

      expect(find.text('こんにちは'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(HomeKeys.customerName)).data,
        '山田　花子 さん',
      );
    });

    testWidgets('作ったあとにプロフィールのドキュメントがなくなったら、お名前を出さず「お客様」にし、作り直さない', (
      tester,
    ) async {
      final profiles = FakeProfileRepository();
      await _openHome(tester, profiles: profiles);
      expect(profiles.created, ['c1']);

      profiles.deleteProfile('c1');
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(HomeKeys.customerName)).data,
        'お客様',
      );
      expect(profiles.created, ['c1']);
      expect(profiles.createCalls, hasLength(1));
    });

    testWidgets('次回のご予約に、いちばん近いこれからの予約の日時・メニュー・「予約確定」を出す', (
      tester,
    ) async {
      await _openHome(
        tester,
        reservations: FakeReservationRepository(
          reservations: [
            _reservation('later', _at(_today.addDays(20), 15)),
            _reservation('next', _at(_today.addDays(12), 12)),
            _reservation(
              'cancelled',
              _at(_today.addDays(1), 10),
              status: ReservationStatus.cancelled,
            ),
            _reservation('past', _at(_today.addDays(-3), 10)),
          ],
        ),
      );

      for (final text in ['次回のご予約', '予約確定', '11月24日（火）12:00〜', '全身整体（60分）']) {
        expect(_textIn(HomeKeys.nextReservation, text), findsOneWidget);
      }
      expect(_textIn(HomeKeys.nextReservation, '予約内容を確認'), findsOneWidget);
    });

    testWidgets('これからの予約がないときは、同じカードで「次回のご予約はありません」を出す', (tester) async {
      await _openHome(
        tester,
        reservations: FakeReservationRepository(
          reservations: [_reservation('past', _at(_today.addDays(-3), 10))],
        ),
      );

      expect(find.byKey(HomeKeys.nextReservation), findsNothing);
      expect(
        _textIn(HomeKeys.noNextReservation, '次回のご予約はありません'),
        findsOneWidget,
      );
      expect(find.byKey(HomeKeys.viewReservation), findsNothing);
    });

    testWidgets('「予約する」のカードに、説明「空き状況を見てそのまま予約」を出す', (tester) async {
      await _openHome(tester);

      expect(_textIn(HomeKeys.reserve, '予約する'), findsOneWidget);
      expect(_textIn(HomeKeys.reserve, '空き状況を見てそのまま予約'), findsOneWidget);
    });

    testWidgets('メニューを、メニュー選択と同じ順に、画像の枠・名前・所要時間と料金で横に並べる', (tester) async {
      await _openHome(tester);

      final xs = [
        for (final menu in seedMenus)
          tester.getTopLeft(find.byKey(HomeKeys.menuCard(menu.id))).dx,
      ];
      expect(xs, orderedEquals([...xs]..sort()));
      final card = find.byKey(HomeKeys.menuCard('zenshin-60'));
      expect(
        find.descendant(of: card, matching: find.byType(MenuImagePlaceholder)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('全身整体')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('60分・¥6,000')),
        findsOneWidget,
      );
    });

    testWidgets('お店の情報に、営業時間と定休日を出す', (tester) async {
      await _openHome(tester);

      expect(_textIn(HomeKeys.shopInfo, 'お店の情報・アクセス'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(HomeKeys.hoursSummary)).data,
        '火・水・木・金・土・日　10:00〜19:00\n定休日：月曜日',
      );
      expect(
        find.descendant(
          of: find.byKey(HomeKeys.shopInfo),
          matching: find.byKey(HomeKeys.hoursSummary),
        ),
        findsOneWidget,
      );
      expect(find.byKey(HomeKeys.hoursSection), findsNothing);
    });

    for (final (name, cutoffHours) in [
      ('当日予約を受け付けないとき', null),
      ('当日予約を受け付けるとき', 1),
    ]) {
      testWidgets('$nameも、今日の空き時間（時刻・「すべて見る」・お電話の一言）を出さない', (
        tester,
      ) async {
        await _openHome(
          tester,
          storeSettings: FakeStoreSettingsRepository(
            rules: BookingRules.defaults.copyWith(
              sameDayCutoffHours: cutoffHours,
            ),
          ),
        );

        expect(find.text('今日の空き時間'), findsNothing);
        expect(find.text('すべて見る'), findsNothing);
        expect(find.text('今日の空き時間はありません'), findsNothing);
        expect(find.text('当日のご予約は、お電話でお受けします'), findsNothing);
        expect(find.text('10:00'), findsNothing);
      });
    }

    testWidgets('お知らせのベル・お知らせの欄・お店の写真を出さない', (tester) async {
      await _openHome(tester);

      expect(find.text('お知らせ'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('お知らせ')), findsNothing);
      expect(find.text('外観'), findsNothing);
      expect(find.text('お店の画像'), findsNothing);
      expect(find.byType(Image), findsNothing);
      expect(
        _inSection(HomeKeys.shopInfo, find.byType(MenuImagePlaceholder)),
        findsNothing,
      );
    });
  });

  group('読み込み中・失敗・メニューなし', () {
    testWidgets('予約の読み込み中は、次回のご予約の部分だけに進行表示を出す', (tester) async {
      final reservations = FakeReservationRepository()..watched.hold = true;
      await _openHome(
        tester,
        reservations: reservations,
        waitFor: find.byKey(HomeKeys.menuCard('zenshin-60')),
      );

      expect(
        _inSection(
          HomeKeys.nextReservationSection,
          find.byKey(AsyncSectionKeys.loading),
        ),
        findsOneWidget,
      );
      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);

      reservations.watched.release();
      await tester.pumpAndSettle();
      expect(find.byKey(HomeKeys.noNextReservation), findsOneWidget);
    });

    testWidgets('予約の読み込みに失敗したら、次回のご予約の部分に「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final reservations = FakeReservationRepository();
      reservations.watched.error = Exception('offline');
      await _openHome(tester, reservations: reservations);

      expect(
        _textIn(HomeKeys.nextReservationSection, '読み込めませんでした'),
        findsOneWidget,
      );

      reservations.watched.error = null;
      await tester.tap(
        _inSection(
          HomeKeys.nextReservationSection,
          find.byKey(AsyncSectionKeys.retry),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('読み込めませんでした'), findsNothing);
      expect(find.byKey(HomeKeys.noNextReservation), findsOneWidget);
    });

    testWidgets('メニューの読み込みに失敗したら、メニューの部分に「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final menus = FakeMenuRepository();
      menus.all.error = Exception('offline');
      await _openHome(tester, menus: menus);

      expect(_textIn(HomeKeys.menuSection, '読み込めませんでした'), findsOneWidget);
      expect(_textIn(HomeKeys.hoursSection, '読み込めませんでした'), findsNothing);

      menus.all.error = null;
      final retry = _inSection(
        HomeKeys.menuSection,
        find.byKey(AsyncSectionKeys.retry),
      );
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(find.text('読み込めませんでした'), findsNothing);
      expect(find.byKey(HomeKeys.menuCard('zenshin-60')), findsOneWidget);
    });

    testWidgets('営業時間の読み込み中は、お店の情報の営業時間の部分に進行表示を出す', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.businessHours.hold = true;
      await _openHome(
        tester,
        storeSettings: storeSettings,
        waitFor: find.byKey(HomeKeys.menuCard('zenshin-60')),
      );

      expect(
        _inSection(HomeKeys.hoursSection, find.byKey(AsyncSectionKeys.loading)),
        findsOneWidget,
      );
      expect(_textIn(HomeKeys.shopInfo, 'お店の情報・アクセス'), findsOneWidget);
      expect(find.byKey(HomeKeys.hoursSummary), findsNothing);

      storeSettings.businessHours.release();
      await tester.pumpAndSettle();
      expect(find.byKey(AsyncSectionKeys.loading), findsNothing);
      expect(find.byKey(HomeKeys.hoursSummary), findsOneWidget);
    });

    testWidgets('休業日の読み込みに失敗しても、お店の情報には営業時間と定休日を出す（要約は休業日を使わない）', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.closed.error = Exception('offline');
      await _openHome(tester, storeSettings: storeSettings);

      expect(find.byKey(HomeKeys.hoursSummary), findsOneWidget);
      expect(find.byKey(HomeKeys.hoursSection), findsNothing);
    });

    testWidgets('営業時間の読み込みに失敗したら、お店の情報に「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.businessHours.error = Exception('offline');
      final app = await _openHome(tester, storeSettings: storeSettings);

      expect(_textIn(HomeKeys.hoursSection, '読み込めませんでした'), findsOneWidget);
      final retry = _inSection(
        HomeKeys.hoursSection,
        find.byKey(AsyncSectionKeys.retry),
      );
      expect(
        find.descendant(
          of: find.byKey(HomeKeys.shopInfo),
          matching: find.byKey(AsyncSectionKeys.retry),
        ),
        findsNothing,
        reason: '「再試行」は、お店の画面に進むカードの中に入れない',
      );

      storeSettings.businessHours.error = null;
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(find.byKey(HomeKeys.hoursSection), findsNothing);
      expect(find.byKey(HomeKeys.hoursSummary), findsOneWidget);
      expect(app.location, '/home', reason: '再試行はお店の画面に進まない');
    });

    testWidgets('公開中のメニューが 1 つもないときは「現在予約できるメニューはありません」', (tester) async {
      await _openHome(
        tester,
        menus: FakeMenuRepository(
          menus: [seedMenus.first.copyWith(isPublished: false)],
        ),
      );

      expect(
        _textIn(HomeKeys.noMenus, '現在予約できるメニューはありません'),
        findsOneWidget,
      );
    });
  });

  group('画面の移動', () {
    testWidgets('「予約内容を確認」を押すと、その予約の予約詳細が開く', (tester) async {
      final app = await _openHome(
        tester,
        reservations: FakeReservationRepository(
          reservations: [_reservation('r1', _at(_today.addDays(12), 12))],
        ),
      );

      await app.tap(HomeKeys.viewReservation);

      expect(app.location, '/mypage/reservations/r1');
      expect(find.byType(ReservationDetailPage), findsOneWidget);
    });

    for (final (name, key) in [
      ('「予約する」', HomeKeys.reserve),
      ('メニューの「一覧」', HomeKeys.menuList),
    ]) {
      testWidgets('$nameを押すと、前に選んでいたものを外して、「予約する」タブのメニュー選択が開く', (
        tester,
      ) async {
        final app = await _openHome(tester);
        app.container.read(reservationFlowProvider.notifier)
          ..selectMenu(seedMenus.first)
          ..selectStartAt(_at(_today.addDays(1), 10));

        await app.tap(key);

        expect(app.location, '/reserve');
        expect(find.byType(MenuSelectionPage), findsOneWidget);
        final draft = app.container.read(reservationFlowProvider);
        expect(draft.menu, isNull);
        expect(draft.startAt, isNull);
        final bar = tester.widget<AppTabBar>(find.byType(AppTabBar));
        expect(bar.selectedIndex, 1, reason: '「予約する」タブに切り替わる');
      });
    }

    testWidgets('メニューのカードを押すと、そのメニューを選んだ状態で「予約する」タブの日時選択が開き、「戻る」でメニュー選択に戻る', (
      tester,
    ) async {
      final app = await _openHome(tester);

      await app.tap(HomeKeys.menuCard('kata-kubi-30'));

      expect(app.location, '/reserve/datetime');
      expect(find.byType(DatetimeSelectionPage), findsOneWidget);
      expect(
        app.container.read(reservationFlowProvider).menu?.id,
        'kata-kubi-30',
      );

      await tester.tap(find.byKey(AppTopBarKeys.back));
      await tester.pumpAndSettle();

      expect(app.location, '/reserve');
      expect(find.byType(MenuSelectionPage), findsOneWidget);
      expect(find.byType(HomePage), findsNothing, reason: 'ホームには戻らない');
    });

    testWidgets('メニューのカードを押すと、前に選んでいた日時は外れる', (tester) async {
      final app = await _openHome(tester);
      app.container.read(reservationFlowProvider.notifier)
        ..selectMenu(seedMenus.first)
        ..selectStartAt(DateTime.utc(2026, 11, 13, 1));

      await app.tap(HomeKeys.menuCard('zenshin-60'));

      final draft = app.container.read(reservationFlowProvider);
      expect(draft.menu?.id, 'zenshin-60');
      expect(draft.startAt, isNull);
    });

    testWidgets('お店の情報を押すと、「お店」タブのお店の画面が開く', (tester) async {
      final app = await _openHome(tester);

      await app.tap(HomeKeys.shopInfo);

      expect(app.location, '/shop');
      expect(find.byType(ShopPage), findsOneWidget);
      expect(find.byKey(AppTabKeys.customerShop), findsOneWidget);
      final bar = tester.widget<AppTabBar>(find.byType(AppTabBar));
      expect(bar.selectedIndex, 2, reason: '「お店」タブに切り替わる');
    });
  });

  group('開いたまま時刻が進む', () {
    testWidgets('アプリが前面に戻ると、その時点の時刻で描き直す（開始時刻を過ぎた予約は出さない）', (
      tester,
    ) async {
      final app = await _openHome(
        tester,
        reservations: FakeReservationRepository(
          reservations: [
            _reservation('next', _at(_today.addDays(1), 10)),
            _reservation('later', _at(_today.addDays(12), 12)),
          ],
        ),
      );
      expect(
        _textIn(HomeKeys.nextReservation, '11月13日（金）10:00〜'),
        findsOneWidget,
      );

      // スリープ中にタイマーが進まず、次回のご予約の開始時刻を過ぎていた。
      app.clock.current = _at(_today.addDays(1), 10, 30);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(
        _textIn(HomeKeys.nextReservation, '11月24日（火）12:00〜'),
        findsOneWidget,
      );
    });
  });

  group('いちばん下', () {
    testWidgets('お店の情報までスクロールすると、タブバーに隠れずに見られる', (tester) async {
      await _openHome(tester);

      await tester.drag(
        find.byKey(HomeKeys.customerName),
        const Offset(0, -5000),
      );
      await tester.pumpAndSettle();
      final shop = tester.getRect(find.byKey(HomeKeys.shopInfo));
      final tabBar = tester.getRect(find.byType(AppTabBar));
      expect(shop.bottom, lessThanOrEqualTo(tabBar.top));
    });
  });
}
