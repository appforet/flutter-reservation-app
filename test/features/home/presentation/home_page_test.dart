import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_brand_mark.dart';
import 'package:reservation_app/core/widgets/app_tab_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/home/presentation/shop_page.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_placeholder.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/reservation/domain/occupied_slot.dart';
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

/// [startAt] からの 30 分の占有の記録。
OccupiedSlot _slot(DateTime startAt) =>
    OccupiedSlot(startAt: startAt, reservationId: 'r');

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

/// 今日の空き時間に出ている時刻（左から順）。
List<String> _slotTimes(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    _inSection(HomeKeys.todaySlotsSection, find.byType(Text)),
  ))
    if (text.data case final data?
        when RegExp(r'^\d{1,2}:\d{2}$').hasMatch(data))
      data,
];

void main() {
  group('並びと文言', () {
    testWidgets('上から、あいさつとお名前・次回のご予約・予約する・今日の空き時間・メニュー・お店の情報の順に並ぶ', (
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
          find.byKey(HomeKeys.todaySlotsSection),
          find.byKey(HomeKeys.menuSection),
          find.byKey(HomeKeys.shopInfo),
        ])
          tester.getTopLeft(finder).dy,
      ];
      expect(ys, orderedEquals([...ys]..sort()));
    });

    testWidgets('上部にお店の印と店名を出す', (tester) async {
      await _openHome(tester);

      expect(find.byType(AppBrandMark), findsOneWidget);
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

  group('今日の空き時間', () {
    testWidgets('今日の空きの予約枠の開始時刻を、早い順に「◎」と並べる', (tester) async {
      await _openHome(
        tester,
        // 日本時間 13:10。13:30 から 18:30 まで。
        now: _at(_today, 13, 10),
        availability: FakeAvailabilityRepository(
          slots: [
            for (final start in [
              _at(_today, 14),
              _at(_today, 14, 30),
              _at(_today.addDays(1), 15),
            ])
              _slot(start),
          ],
        ),
      );

      expect(_slotTimes(tester), [
        '13:30',
        '15:00',
        '15:30',
        '16:00',
        '16:30',
        '17:00',
        '17:30',
        '18:00',
        '18:30',
      ]);
      expect(
        _inSection(
          HomeKeys.todaySlot(_at(_today, 13, 30)),
          find.text('◎'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('時刻の下に、当日の予約はお電話で受けることを出す（予約できるのは翌日から）', (tester) async {
      await _openHome(tester);

      expect(
        _textIn(HomeKeys.todaySlotsSection, '当日のご予約は、お電話でお受けします'),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.byKey(HomeKeys.todaySlotsNote)).dy,
        greaterThan(
          tester
              .getBottomLeft(find.byKey(HomeKeys.todaySlot(_at(_today, 10))))
              .dy,
        ),
      );
    });

    testWidgets('空きの予約枠がないときは、当日の予約の一言を出さない', (tester) async {
      await _openHome(tester, now: _at(_today, 18, 40));

      expect(find.byKey(HomeKeys.noTodaySlots), findsOneWidget);
      expect(find.byKey(HomeKeys.todaySlotsNote), findsNothing);
    });

    testWidgets('時刻の札は、読み上げでは「10:00 空きあり」のボタンになり、押せる', (tester) async {
      final semantics = tester.ensureSemantics();
      await _openHome(tester);

      expect(
        tester.getSemantics(find.byKey(HomeKeys.todaySlot(_at(_today, 10)))),
        matchesSemantics(
          isButton: true,
          hasTapAction: true,
          label: '10:00 空きあり',
        ),
      );
      semantics.dispose();
    });

    testWidgets('休業日は、お店の情報と同じ購読（今日〜30 日後）を使い、今日の分を別に読まない', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      await _openHome(tester, storeSettings: storeSettings);

      expect(storeSettings.closed.listenCount, 1);
    });

    testWidgets('今日が休業日なら「今日の空き時間はありません」', (tester) async {
      await _openHome(
        tester,
        storeSettings: FakeStoreSettingsRepository(closedDates: {_today}),
      );

      expect(_slotTimes(tester), isEmpty);
      expect(
        _textIn(HomeKeys.noTodaySlots, '今日の空き時間はありません'),
        findsOneWidget,
      );
    });

    testWidgets('今日が定休日なら「今日の空き時間はありません」', (tester) async {
      // 2026-11-16 は月曜（定休日）。
      await _openHome(tester, now: _at(const JstDate(2026, 11, 16), 9));

      expect(find.byKey(HomeKeys.noTodaySlots), findsOneWidget);
    });

    testWidgets('予約を受け付ける担当者がいないときは「今日の空き時間はありません」', (tester) async {
      await _openHome(
        tester,
        availability: FakeAvailabilityRepository(staffMember: null),
      );

      expect(find.byKey(HomeKeys.noTodaySlots), findsOneWidget);
    });

    testWidgets('開いたまま予約枠の開始時刻を過ぎると、その時刻を消す', (tester) async {
      final app = await _openHome(tester, now: _at(_today, 18, 10));
      expect(_slotTimes(tester), ['18:30']);

      app.clock.current = _at(_today, 18, 30);
      await tester.pump(const Duration(minutes: 20));
      await tester.pumpAndSettle();

      expect(_slotTimes(tester), isEmpty);
      expect(find.byKey(HomeKeys.noTodaySlots), findsOneWidget);
    });

    testWidgets('予約枠の間隔が 60 分なら、1 時間おきの予約枠を出す（#112 要件 18）', (tester) async {
      await _openHome(
        tester,
        now: _at(_today, 13, 10),
        storeSettings: FakeStoreSettingsRepository(
          rules: BookingRules.defaults.copyWith(slotIntervalMinutes: 60),
        ),
      );

      expect(_slotTimes(tester), ['14:00', '15:00', '16:00', '17:00', '18:00']);
    });

    group('当日予約を受け付けるとき（#112 要件 18・19・20）', () {
      FakeStoreSettingsRepository cutoff(int hours) =>
          FakeStoreSettingsRepository(
            rules: BookingRules.defaults.copyWith(sameDayCutoffHours: hours),
          );

      testWidgets('締切を過ぎた予約枠は出さない（開始3時間前で今が 13:10 なら、16:30 から）', (
        tester,
      ) async {
        await _openHome(
          tester,
          now: _at(_today, 13, 10),
          storeSettings: cutoff(3),
        );

        expect(_slotTimes(tester), [
          '16:30',
          '17:00',
          '17:30',
          '18:00',
          '18:30',
        ]);
      });

      testWidgets('「当日のご予約は、お電話でお受けします」は出さない', (tester) async {
        await _openHome(tester, storeSettings: cutoff(1));

        expect(
          find.byKey(HomeKeys.todaySlot(_at(_today, 10, 30))),
          findsOneWidget,
        );
        expect(find.byKey(HomeKeys.todaySlotsNote), findsNothing);
      });

      testWidgets('時刻を押したときの行き先は、今のまま（予約の流れの最初）', (tester) async {
        final app = await _openHome(tester, storeSettings: cutoff(1));

        await app.tap(HomeKeys.todaySlot(_at(_today, 10, 30)));

        expect(app.location, AppRoutes.reserve);
      });

      testWidgets('開いたまま締切の時刻を過ぎると、その時刻を消す', (tester) async {
        // 開始1時間前で今が 17:20 なら、18:30 だけ。17:30 に 18:30 の締切が来る。
        final app = await _openHome(
          tester,
          now: _at(_today, 17, 20),
          storeSettings: cutoff(1),
        );
        expect(_slotTimes(tester), ['18:30']);

        app.clock.current = _at(_today, 17, 30);
        await tester.pump(const Duration(minutes: 10));
        await tester.pumpAndSettle();

        expect(_slotTimes(tester), isEmpty);
      });

      testWidgets('設定を読めないときは、既定の値で数えず、今日の空き時間に「再試行」を出し、再試行で読み直す', (
        tester,
      ) async {
        final storeSettings = cutoff(3);
        storeSettings.bookingRules.error = Exception('unavailable');
        final app = await _openHome(
          tester,
          now: _at(_today, 13, 10),
          storeSettings: storeSettings,
        );

        expect(
          _textIn(HomeKeys.todaySlotsSection, '読み込めませんでした'),
          findsOneWidget,
        );
        expect(_slotTimes(tester), isEmpty);

        storeSettings.bookingRules.error = null;
        await tester.ensureVisible(
          _inSection(
            HomeKeys.todaySlotsSection,
            find.byKey(AsyncSectionKeys.retry),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          _inSection(
            HomeKeys.todaySlotsSection,
            find.byKey(AsyncSectionKeys.retry),
          ),
        );
        await tester.pumpAndSettle();

        expect(_slotTimes(tester).first, '16:30');
        expect(app.location, AppRoutes.home);
      });
    });

    testWidgets('占有の記録が増えると、表示も変わる', (tester) async {
      final availability = FakeAvailabilityRepository();
      await _openHome(
        tester,
        now: _at(_today, 17, 40),
        availability: availability,
      );
      expect(_slotTimes(tester), ['18:00', '18:30']);

      availability.book(_at(_today, 18), 30);
      await tester.pumpAndSettle();

      expect(_slotTimes(tester), ['18:30']);
    });

    testWidgets('開いたまま日付が変わると、新しい今日の空き時間を出す', (tester) async {
      // 日本時間 2026-11-12（木）23:50。
      final app = await _openHome(tester, now: _at(_today, 23, 50));
      expect(find.byKey(HomeKeys.noTodaySlots), findsOneWidget);

      app.clock.current = _at(
        _today.addDays(1),
        0,
      ).add(const Duration(seconds: 1));
      await tester.pump(const Duration(minutes: 10));
      await tester.pumpAndSettle();

      expect(_slotTimes(tester), hasLength(18));
      expect(_slotTimes(tester).first, '10:00');
    });
  });

  group('前面に戻ったとき', () {
    testWidgets('日付をまたいで前面に戻ると、前の日の記録で数えず、新しい今日の記録で数え直す（スリープ中はタイマーが進まない）', (
      tester,
    ) async {
      final availability = FakeAvailabilityRepository();
      final app = await _openHome(
        tester,
        now: _at(_today, 23, 50),
        availability: availability,
      );
      expect(find.byKey(HomeKeys.noTodaySlots), findsOneWidget);

      // タイマーは鳴らさずに、時計だけが翌日の 18:10 になり、その間に 18:30 が埋まった。
      final tomorrow = _today.addDays(1);
      app.clock.current = _at(tomorrow, 18, 10);
      availability.book(_at(tomorrow, 18, 30), 30);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(
        _slotTimes(tester),
        isNot(contains('18:30')),
        reason: '前の日の占有の記録で、新しい今日の予約枠を数えない',
      );

      await tester.pumpAndSettle();
      expect(_slotTimes(tester), isEmpty);
      expect(find.byKey(HomeKeys.noTodaySlots), findsOneWidget);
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
      expect(_slotTimes(tester), isNotEmpty);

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

    testWidgets('占有の記録の読み込み中は、今日の空き時間の部分だけに進行表示を出す', (tester) async {
      final availability = FakeAvailabilityRepository()..occupied.hold = true;
      await _openHome(
        tester,
        availability: availability,
        waitFor: find.byKey(HomeKeys.menuCard('zenshin-60')),
      );

      expect(
        _inSection(
          HomeKeys.todaySlotsSection,
          find.byKey(AsyncSectionKeys.loading),
        ),
        findsOneWidget,
      );
      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);

      availability.occupied.release();
      await tester.pumpAndSettle();
      expect(_slotTimes(tester), hasLength(18));
    });

    testWidgets('占有の記録の読み込みに失敗したら、今日の空き時間の部分に「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final availability = FakeAvailabilityRepository();
      availability.occupied.error = Exception('offline');
      await _openHome(tester, availability: availability);

      expect(
        _textIn(HomeKeys.todaySlotsSection, '読み込めませんでした'),
        findsOneWidget,
      );
      expect(_textIn(HomeKeys.menuSection, '読み込めませんでした'), findsNothing);

      availability.occupied.error = null;
      final retry = _inSection(
        HomeKeys.todaySlotsSection,
        find.byKey(AsyncSectionKeys.retry),
      );
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(find.text('読み込めませんでした'), findsNothing);
      expect(_slotTimes(tester), hasLength(18));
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
      ('今日の空き時間の時刻', HomeKeys.todaySlot(_at(_today, 10))),
      ('今日の空き時間の「すべて見る」', HomeKeys.todaySlotsSeeAll),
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
