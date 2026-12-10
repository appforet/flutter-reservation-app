import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_tab_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/reservation/domain/staff_member.dart';
import 'package:reservation_app/features/reservation/presentation/booking_action_bar.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_availability_repository.dart';
import '../../../support/fake_store_settings_repository.dart';

const _customer = AuthUser(uid: 'c1', isAnonymous: true, displayName: 'ゲスト');

// 既定の今は 2026-11-12（木）9:00。当日予約は受け付けないが、表は今日の 12 日（木）
// 〜18 日（水）。予約できるのは 13 日（金）から。16 日（月）は定休日。
const _today = JstDate(2026, 11, 12);
const _friday = JstDate(2026, 11, 13);
const _saturday = JstDate(2026, 11, 14);
const _sunday = JstDate(2026, 11, 15);
const _monday = JstDate(2026, 11, 16);
const _ten = JstTime(10, 0);

/// 縦の短い画面で、表のます目の部分を本文の見えている所に出す（下の欄と下の
/// タブで、最初は表が隠れていることがある）。
Future<void> _revealTableBody(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(WeekTableKeys.body));
  await tester.pumpAndSettle();
}

/// メニュー選択から [menuId] のカードを押して「日時を選ぶ」で、日時選択を開く。
Future<AppHarness> _openDatetime(
  WidgetTester tester, {
  String menuId = 'zenshin-60',
  FakeStoreSettingsRepository? storeSettings,
  FakeAvailabilityRepository? availability,
  DateTime? now,
  double textScale = 1,
  Size size = const Size(390, 844),
  bool settle = true,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _customer),
    storeSettings: storeSettings,
    availability: availability,
    now: now,
    textScale: textScale,
    size: size,
    // 最初に開くホームも占有の記録・営業時間を読むので、読み込み中のまま止めている
    // ときは待たない。
    settle: settle,
  );
  await app.open('/reserve');
  // 縦の短い画面では、カードが下の欄に隠れていることがある。
  await tester.ensureVisible(
    find.byKey(MenuSelectionKeys.card(menuId), skipOffstage: false),
  );
  await tester.pumpAndSettle();
  // カードより一覧の見えている所が低いときもあるので、カードの上の端の近くを押す。
  final card = tester.getRect(find.byKey(MenuSelectionKeys.card(menuId)));
  await tester.tapAt(Offset(card.center.dx, card.top + 8));
  await tester.pump();
  await tester.tap(find.byKey(MenuSelectionKeys.next));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // 進行表示が回り続けるので pumpAndSettle は使えない。画面の切り替えの動きを待つ。
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
  return app;
}

Finder _cell(JstDate date, JstTime time) =>
    find.byKey(WeekTableKeys.cell(date, time));

Finder _header(JstDate date) => find.byKey(WeekTableKeys.header(date));

String _yearMonth(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(DatetimeSelectionKeys.yearMonth)).data!;

bool _enabled(WidgetTester tester, Key key) =>
    tester
        .widget<ButtonStyleButton>(
          find
              .descendant(
                of: find.byKey(key),
                matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
              )
              .first,
        )
        .onPressed !=
    null;

String _selectedText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(DatetimeSelectionKeys.selected)).data!;

/// [date] の [time] の ◎ を押して選び、「確認画面へ」で内容の確認に進む。
Future<void> _choose(AppHarness app, JstDate date, JstTime time) async {
  await app.tap(WeekTableKeys.cell(date, time));
  await app.tap(DatetimeSelectionKeys.next);
}

Color? _headerTextColor(WidgetTester tester, JstDate date) => tester
    .widget<RichText>(
      find.descendant(of: _header(date), matching: find.byType(RichText)).first,
    )
    .text
    .style
    ?.color;

/// 日時選択の本文全体のスクロールの位置。
ScrollPosition _bodyPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(DatetimeSelectionKeys.body),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

/// 表が、縦の短い画面でも縮まず、営業時間の 18 行（10:00〜18:30）をすべて並べた
/// 高さになっている（表の中ではスクロールしない）。
void _expectTableShowsAllRows(WidgetTester tester) {
  final table = tester.getRect(find.byType(WeekTable));
  final header = tester.getRect(_header(_friday));
  final rowHeight = tester.getRect(_cell(_friday, _ten)).height;
  expect(
    table.height,
    greaterThanOrEqualTo(header.height + rowHeight * 18 - 0.01),
  );
}

/// [finder] のうち、上部バーと、下のタブ（通知が出ていれば通知）の間に見えて
/// いる所の真ん中（どちらも本文の上に重なるので、そこをなぞると本文をなぞれない）。
Offset _visibleCenter(WidgetTester tester, Finder finder) {
  final visible = Rect.fromLTRB(
    0,
    tester.getRect(find.byType(AppTopBar)).bottom,
    tester.view.physicalSize.width,
    [
      tester.getRect(find.byType(AppTabBar)).top,
      // 下の欄（「確認画面へ」）も本文の下で終わる。
      tester.getRect(find.byType(BookingActionBar)).top,
      // 通知も本文の上に重なる。
      if (find.byType(SnackBar).evaluate().isNotEmpty)
        tester.getRect(find.byType(SnackBar)).top,
    ].reduce(math.min),
  );
  return tester.getRect(finder).intersect(visible).center;
}

/// [date] の [time] のます目の印の文字（◎・×・休・−）。
String _markText(WidgetTester tester, JstDate date, JstTime time) => tester
    .widget<Text>(
      find.descendant(of: _cell(date, time), matching: find.byType(Text)),
    )
    .data!;

/// [date] の [time] のます目が電話の印か。
bool _isPhone(WidgetTester tester, JstDate date, JstTime time) => find
    .descendant(of: _cell(date, time), matching: find.byType(AppIcon))
    .evaluate()
    .isNotEmpty;

/// 上部バーの「戻る」を押す。
Future<void> _back(WidgetTester tester) async {
  await tester.tap(find.byKey(AppTopBarKeys.back));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('手順の表示と、選んだメニューの欄（名前と所要時間）が上に出る', (tester) async {
    await _openDatetime(tester);

    expect(find.text('日時'), findsOneWidget);
    expect(find.text('全身整体（60分）'), findsOneWidget);
  });

  testWidgets('選んだメニューの「変更」で、メニュー選択に戻る', (tester) async {
    final app = await _openDatetime(tester);

    await app.tap(DatetimeSelectionKeys.changeMenu);

    expect(app.location, '/reserve');
    expect(app.container.read(reservationFlowProvider).menu?.id, 'zenshin-60');
  });

  group('週の表', () {
    testWidgets('当日予約を受け付けないときも、最初に今日から 7 日の表が出る', (tester) async {
      await _openDatetime(tester);

      for (var i = 0; i < 7; i++) {
        expect(_header(_today.addDays(i)), findsOneWidget);
      }
      expect(_header(_today.addDays(7)), findsNothing);
      expect(_yearMonth(tester), '2026年 11月12日〜18日');
    });

    testWidgets('列の見出しは曜日と日付の 2 段で、土曜は青・日曜は赤', (tester) async {
      await _openDatetime(tester);

      expect(
        find.descendant(of: _header(_saturday), matching: find.text('11/14')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _header(_saturday), matching: find.text('土')),
        findsOneWidget,
      );
      expect(_headerTextColor(tester, _saturday), AppColors.saturday);
      expect(_headerTextColor(tester, _sunday), AppColors.sunday);
      expect(_headerTextColor(tester, _friday), isNot(AppColors.saturday));
    });

    testWidgets('「前の週」「次の週」で 7 日ずつ動き、期間の外にしか動けない方向は押せない', (
      tester,
    ) async {
      final app = await _openDatetime(tester);
      const previous = DatetimeSelectionKeys.previousWeek;
      const next = DatetimeSelectionKeys.nextWeek;

      expect(_enabled(tester, previous), isFalse);
      expect(_enabled(tester, next), isTrue);

      await app.tap(next);
      expect(_header(const JstDate(2026, 11, 19)), findsOneWidget);
      expect(_header(_today), findsNothing);
      expect(_enabled(tester, previous), isTrue);

      await app.tap(next);
      expect(_yearMonth(tester), '2026年 11月26日〜12月2日');

      await app.tap(next);
      await app.tap(next);
      // 5 週目は 12-10〜12-16。30 日後（12-12）までが期間で、それより後は「−」。
      expect(_header(const JstDate(2026, 12, 10)), findsOneWidget);
      expect(_enabled(tester, next), isFalse);
      expect(
        tester.getSemantics(_cell(const JstDate(2026, 12, 12), _ten)),
        isSemantics(label: '12月12日（土）10:00、予約できます'),
      );
      expect(
        tester.getSemantics(_cell(const JstDate(2026, 12, 13), _ten)),
        isSemantics(label: '12月13日（日）10:00、受け付けていません'),
      );

      await app.tap(previous);
      expect(_header(const JstDate(2026, 12, 3)), findsOneWidget);
    });

    testWidgets('年をまたぐ週は「2026年 12月26日〜2027年 1月1日」', (tester) async {
      // 日本時間 2026-12-26 0:00。最初の週は今日（12-26）〜2027-01-01。
      await _openDatetime(tester, now: DateTime.utc(2026, 12, 25, 15));

      expect(_yearMonth(tester), '2026年 12月26日〜2027年 1月1日');
    });

    testWidgets('凡例が表の上に、当日の案内が表の下に出る', (tester) async {
      await _openDatetime(tester);

      for (final text in [
        '予約できます',
        '予約不可',
        'お休み',
        '受付時間外',
        '当日のご予約は、お電話でお問い合わせください',
        '00-0000-0000',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      final table = tester.getRect(find.byType(WeekTable));
      expect(
        tester.getBottomLeft(find.text('予約できます')).dy,
        lessThan(table.top),
      );
      expect(
        tester.getTopLeft(find.text('00-0000-0000')).dy,
        greaterThan(table.bottom),
      );
    });

    testWidgets('電話番号を押すと、差し替えたリンクを開く処理が tel: の URL で呼ばれる', (tester) async {
      final app = await _openDatetime(tester);

      await app.tap(DatetimeSelectionKeys.phoneLink);

      expect(app.urlOpener.opened, [Uri.parse('tel:0000000000')]);
    });

    testWidgets('電話をかけられなかったとき（開けるアプリがない・失敗）は、記録して画面はそのまま', (
      tester,
    ) async {
      final app = await _openDatetime(tester);

      app.urlOpener.result = false;
      await app.tap(DatetimeSelectionKeys.phoneLink);
      app.urlOpener.error = Exception('no handler');
      await app.tap(DatetimeSelectionKeys.phoneLink);

      expect(tester.takeException(), isNull);
      expect(app.logger.errors, hasLength(2));
      expect(app.location, '/reserve/datetime');
    });
  });

  group('ます目', () {
    testWidgets('最初は何も選んでおらず、「確認画面へ」は押せない', (tester) async {
      await _openDatetime(tester);

      expect(_selectedText(tester), '未選択');
      expect(_enabled(tester, DatetimeSelectionKeys.next), isFalse);
    });

    testWidgets('◎ を押すと、その日時を選び、「選択中の日時」に出て、その枠と日の見出しが目立つ', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = await _openDatetime(tester);

      await app.tap(WeekTableKeys.cell(_friday, _ten));

      expect(app.location, '/reserve/datetime', reason: '押しただけでは進まない');
      expect(
        app.container.read(reservationFlowProvider).startAt,
        _friday.at(_ten),
      );
      expect(_selectedText(tester), '11月13日（金）10:00〜');
      expect(_enabled(tester, DatetimeSelectionKeys.next), isTrue);
      expect(
        tester.getSemantics(_cell(_friday, _ten)),
        isSemantics(label: '11月13日（金）10:00、予約できます', isSelected: true),
      );
      expect(
        tester.getSemantics(_header(_friday)),
        isSemantics(isSelected: true),
      );

      // 別の ◎ を押すと選び直せる。
      await app.tap(WeekTableKeys.cell(_saturday, _ten));
      expect(_selectedText(tester), '11月14日（土）10:00〜');
      expect(
        tester.getSemantics(_cell(_friday, _ten)),
        isSemantics(label: '11月13日（金）10:00、予約できます', isSelected: false),
      );
      semantics.dispose();
    });

    testWidgets('「確認画面へ」で、選んだ日時の内容の確認に進む', (tester) async {
      final app = await _openDatetime(tester);

      await _choose(app, _friday, _ten);

      expect(app.location, '/reserve/confirm');
      expect(
        app.container.read(reservationFlowProvider).startAt,
        _friday.at(_ten),
      );
    });

    testWidgets('選んだ枠が埋まったら、選んでいないことにして「確認画面へ」を押せなくする', (
      tester,
    ) async {
      final app = await _openDatetime(tester);
      await app.tap(WeekTableKeys.cell(_friday, _ten));

      app.availability.book(_friday.at(_ten), 60);
      await tester.pumpAndSettle();

      expect(_selectedText(tester), '未選択');
      expect(_enabled(tester, DatetimeSelectionKeys.next), isFalse);
    });

    testWidgets('印は ◎・×・休（定休日・休業日）・−（営業時間外・期間の外）', (tester) async {
      await _openDatetime(
        tester,
        availability: FakeAvailabilityRepository()..book(_friday.at(_ten), 60),
      );

      String markAt(JstDate date, JstTime time) => tester
          .widget<Text>(
            find.descendant(of: _cell(date, time), matching: find.byType(Text)),
          )
          .data!;

      expect(markAt(_friday, _ten), '×');
      expect(markAt(_friday, const JstTime(11, 0)), '◎');
      expect(markAt(_monday, _ten), '休');

      // 5 週目（12-10〜12-16）の、期間（12-12 まで）の外の営業日は「−」。
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byKey(DatetimeSelectionKeys.nextWeek));
        await tester.pumpAndSettle();
      }
      expect(markAt(const JstDate(2026, 12, 13), _ten), '−');
      expect(markAt(const JstDate(2026, 12, 14), _ten), '休', reason: '月曜は定休日');
    });

    testWidgets('最後の週の、期間の外の日の臨時の休業日も「休」にする（定休日の曜日とそろえる）', (
      tester,
    ) async {
      await _openDatetime(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {const JstDate(2026, 12, 16)},
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byKey(DatetimeSelectionKeys.nextWeek));
        await tester.pumpAndSettle();
      }
      final mark = tester
          .widget<Text>(
            find.descendant(
              of: _cell(const JstDate(2026, 12, 16), _ten),
              matching: find.byType(Text),
            ),
          )
          .data;
      expect(mark, '休', reason: '12-16 は期間（12-12 まで）の外の水曜');
    });

    testWidgets('休・− のますは、画面の地の色にする（× のますと見分ける、#33 要件 35）', (
      tester,
    ) async {
      await _openDatetime(
        tester,
        availability: FakeAvailabilityRepository()..book(_friday.at(_ten), 60),
      );

      Color? backgroundOf(Finder cell) => tester
          .widget<Container>(
            find.descendant(of: cell, matching: find.byType(Container)).first,
          )
          .color;

      expect(backgroundOf(_cell(_friday, _ten)), isNull);
      expect(backgroundOf(_cell(_monday, _ten)), AppColors.bg);
    });

    testWidgets('× と - は押せない', (tester) async {
      final app = await _openDatetime(
        tester,
        availability: FakeAvailabilityRepository()..book(_friday.at(_ten), 60),
      );

      await tester.tap(_cell(_friday, _ten));
      await tester.pumpAndSettle();
      expect(app.location, '/reserve/datetime');

      await tester.tap(_cell(_monday, _ten));
      await tester.pumpAndSettle();
      expect(app.location, '/reserve/datetime');
      expect(app.container.read(reservationFlowProvider).startAt, isNull);
    });

    testWidgets('読み上げ用の名前が「11月13日（金）10:00、予約できます」の形で、◎ だけが押せる対象', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _openDatetime(
        tester,
        availability: FakeAvailabilityRepository()
          ..book(_friday.at(const JstTime(11, 0)), 30),
      );

      expect(
        tester.getSemantics(_cell(_friday, _ten)),
        isSemantics(
          label: '11月13日（金）10:00、予約できます',
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(_cell(_friday, const JstTime(11, 0))),
        isSemantics(
          label: '11月13日（金）11:00、予約できません',
          isButton: false,
          hasTapAction: false,
        ),
      );
      expect(
        tester.getSemantics(_cell(_monday, _ten)),
        isSemantics(
          label: '11月16日（月）10:00、お休みです',
          isButton: false,
          hasTapAction: false,
        ),
      );
      semantics.dispose();
    });

    testWidgets('表示中に占有の記録が増えると、その ◎ が × に変わる', (tester) async {
      final app = await _openDatetime(tester);
      expect(
        tester.getSemantics(_cell(_friday, _ten)),
        isSemantics(label: '11月13日（金）10:00、予約できます'),
      );

      app.availability.book(_friday.at(_ten), 60);
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(_cell(_friday, _ten)),
        isSemantics(label: '11月13日（金）10:00、予約できません'),
      );
      // 60 分のメニューなので、9:30 の枠はなく、10:30 も重なって ×、11:00 は ◎。
      expect(
        tester.getSemantics(_cell(_friday, const JstTime(10, 30))),
        isSemantics(label: '11月13日（金）10:30、予約できません'),
      );
      expect(
        tester.getSemantics(_cell(_friday, const JstTime(11, 0))),
        isSemantics(label: '11月13日（金）11:00、予約できます'),
      );
    });
  });

  testWidgets('「確認画面へ」をすばやく 2 回押しても、内容の確認は 1 枚だけ開く', (tester) async {
    final app = await _openDatetime(tester);
    await app.tap(WeekTableKeys.cell(_friday, _ten));

    await tester.tap(find.byKey(DatetimeSelectionKeys.next));
    await tester.tap(
      find.byKey(DatetimeSelectionKeys.next),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();

    expect(app.location, '/reserve/confirm');
    expect(
      app.container.read(reservationFlowProvider).startAt,
      _friday.at(_ten),
    );
    await _back(tester);
    expect(app.location, '/reserve/datetime');
  });

  testWidgets('開いている間に日付が変わると、予約できる期間を求め直す（当日になった列を ◎ のまま残さない）', (
    tester,
  ) async {
    // 日本時間 2026-11-12 23:50。表は 12 日〜18 日で、13 日の 10:00 は ◎。
    final app = await _openDatetime(
      tester,
      now: DateTime.utc(2026, 11, 12, 14, 50),
    );
    expect(_header(_today), findsOneWidget);
    expect(_markText(tester, _friday, _ten), '◎');

    // 日本時間 11-13 0:00 を過ぎた。表は 13 日からになり、当日の 13 日は電話の印。
    app.clock.current = DateTime.utc(2026, 11, 12, 15, 0, 1);
    await tester.pump(const Duration(minutes: 10));
    await tester.pumpAndSettle();

    expect(_header(_today), findsNothing);
    expect(
      find.descendant(of: _header(_friday), matching: find.text('今日')),
      findsOneWidget,
    );
    expect(_isPhone(tester, _friday, _ten), isTrue);
    expect(_header(const JstDate(2026, 11, 19)), findsOneWidget);
  });

  testWidgets('前面に戻ったとき、日付が変わっていたら、タイマーを待たずに予約できる期間を求め直す（#274）', (
    tester,
  ) async {
    // 日本時間 2026-11-12 23:50。表は 12 日〜18 日で、13 日の 10:00 は ◎。
    final app = await _openDatetime(
      tester,
      now: DateTime.utc(2026, 11, 12, 14, 50),
    );
    expect(_header(_today), findsOneWidget);
    expect(_markText(tester, _friday, _ten), '◎');

    // スリープ中にタイマーが進まず、日本時間 11-13 0:30 になっていた。
    app.clock.current = DateTime.utc(2026, 11, 12, 15, 30);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(_header(_today), findsNothing);
    expect(
      find.descendant(of: _header(_friday), matching: find.text('今日')),
      findsOneWidget,
    );
    expect(_isPhone(tester, _friday, _ten), isTrue);
    expect(_header(const JstDate(2026, 11, 19)), findsOneWidget);
  });

  testWidgets('前面に戻ったとき、日付が変わっていなければ、選んでいる日時と出している週はそのまま（#274）', (
    tester,
  ) async {
    final app = await _openDatetime(tester);
    await app.tap(DatetimeSelectionKeys.nextWeek);
    const nextFriday = JstDate(2026, 11, 20);
    await app.tap(WeekTableKeys.cell(nextFriday, _ten));
    expect(_selectedText(tester), '11月20日（金）10:00〜');

    // 同じ日の 9:30 に前面に戻る。
    app.clock.current = _today.at(const JstTime(9, 30));
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(_selectedText(tester), '11月20日（金）10:00〜');
    expect(_header(nextFriday), findsOneWidget);
    expect(_header(_today), findsNothing);
  });

  // 内容の確認の下にある日時選択も、前面に戻ったことを受ける。内容の確認は予約できる
  // 期間を読まないので、そのまま。日時選択に戻ると、止めていたタイマーがすぐ鳴るので、
  // この場合は #274 の前から同じ結果になる（今の動きを残すためのテスト）。
  testWidgets('内容の確認を開いている間に日付が変わって前面に戻っても、内容の確認のままで、戻ると今日からの表になる（#274）', (
    tester,
  ) async {
    // 日本時間 2026-11-12 23:50。
    final app = await _openDatetime(
      tester,
      now: DateTime.utc(2026, 11, 12, 14, 50),
    );
    await _choose(app, _friday, _ten);
    expect(app.location, '/reserve/confirm');

    // スリープ中にタイマーが進まず、日本時間 11-13 0:30 になっていた。
    app.clock.current = DateTime.utc(2026, 11, 12, 15, 30);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(app.location, '/reserve/confirm');

    await _back(tester);

    expect(app.location, '/reserve/datetime');
    expect(_header(_today), findsNothing);
    expect(
      find.descendant(of: _header(_friday), matching: find.text('今日')),
      findsOneWidget,
    );
    expect(_isPhone(tester, _friday, _ten), isTrue);
    expect(_selectedText(tester), '未選択');
  });

  group('予約の決まりの設定（#112 要件 9・10・15・19・20）', () {
    // 既定の今は 2026-11-12（木）9:00。
    const today = JstDate(2026, 11, 12);

    FakeStoreSettingsRepository withRules(BookingRules rules) =>
        FakeStoreSettingsRepository(rules: rules);

    /// [date] の [time] のます目の印。
    String mark(WidgetTester tester, JstDate date, JstTime time) => tester
        .widget<Text>(
          find.descendant(of: _cell(date, time), matching: find.byType(Text)),
        )
        .data!;

    String notice(WidgetTester tester) => tester
        .widget<Text>(find.byKey(DatetimeSelectionKeys.sameDayNotice))
        .data!;

    testWidgets('当日予約を受け付けない（既定）ときは、今日の列に ◎ を出さず、お電話の案内を出す', (tester) async {
      await _openDatetime(tester);

      expect(_header(today), findsOneWidget);
      for (var hour = 10; hour <= 18; hour++) {
        final time = JstTime(hour, 0);
        expect(
          find.descendant(of: _cell(today, time), matching: find.text('◎')),
          findsNothing,
        );
      }
      expect(notice(tester), '当日のご予約は、お電話でお問い合わせください');
      expect(find.byKey(DatetimeSelectionKeys.phoneLink), findsOneWidget);
    });

    testWidgets('当日予約を受け付ける（開始3時間前）ときは、今日の列から出し、締切を過ぎた予約枠は「-」', (
      tester,
    ) async {
      await _openDatetime(
        tester,
        storeSettings: withRules(
          BookingRules.defaults.copyWith(sameDayCutoffHours: 3),
        ),
      );

      expect(_header(today), findsOneWidget);
      // 9:00 の 3 時間後は 12:00。12:00 ちょうどは予約できず、12:30 から。
      expect(mark(tester, today, const JstTime(12, 0)), '−');
      expect(mark(tester, today, const JstTime(10, 0)), '−');
      expect(mark(tester, today, const JstTime(12, 30)), '◎');
      // 案内は、アプリで受け付ける締切に替わり、電話番号のリンクは残す。
      expect(notice(tester), '当日のご予約は、開始の3時間前までアプリで受け付けます');
      expect(find.byKey(DatetimeSelectionKeys.phoneLink), findsOneWidget);
    });

    testWidgets('予約を受け付ける期間（2週間先まで）の最後の日（11/26）まで予約でき、その先の週には進めない', (
      tester,
    ) async {
      final app = await _openDatetime(
        tester,
        storeSettings: withRules(
          BookingRules.defaults.copyWith(bookingDaysAhead: 14),
        ),
      );

      await app.tap(DatetimeSelectionKeys.nextWeek);
      await app.tap(DatetimeSelectionKeys.nextWeek);
      expect(_header(const JstDate(2026, 11, 26)), findsOneWidget);
      await _revealTableBody(tester);

      expect(mark(tester, const JstDate(2026, 11, 26), _ten), '◎');
      // 最後の週は 11/26〜12/2 で、11/27 からは期間の外なので「−」。
      expect(mark(tester, const JstDate(2026, 11, 27), _ten), '−');
      expect(_header(const JstDate(2026, 12, 3)), findsNothing);
      expect(_enabled(tester, DatetimeSelectionKeys.nextWeek), isFalse);
    });

    testWidgets(
      '開いたまま締切を過ぎた今日の予約枠を確定すると、断って表に戻し、その枠は「-」で選んでいないことにする（占有の記録は読み直さない）',
      (
        tester,
      ) async {
        final app = await _openDatetime(
          tester,
          storeSettings: withRules(
            BookingRules.defaults.copyWith(sameDayCutoffHours: 3),
          ),
        );
        final listened = app.availability.occupied.listenCount;
        await _choose(app, today, const JstTime(12, 30));
        expect(find.byType(ReservationConfirmPage), findsOneWidget);

        // 9:31 になってから確定する（12:30 の締切 9:30 を過ぎた）。
        app.clock.current = today.at(const JstTime(9, 31));
        await app.tap(ReservationConfirmKeys.confirmButton);

        expect(find.byType(ReservationConfirmPage), findsNothing);
        expect(
          find.text('選んだ日時は予約できなくなりました。別の日時をお選びください'),
          findsOneWidget,
        );
        expect(app.reservations.createCalls, 0);
        await _revealTableBody(tester);
        expect(mark(tester, today, const JstTime(12, 30)), '−');
        expect(_selectedText(tester), '未選択');
        expect(app.availability.occupied.listenCount, listened);
      },
    );

    testWidgets(
      '開いたまま今日の予約枠の締切の時刻になると、その枠を「−」にし、選んでいたら選んでいないことにする（PR #130 のレビュー）',
      (
        tester,
      ) async {
        // 9:00 に開くと、開始3時間前なので今日の 12:30 から ◎。12:30 の締切は 9:30。
        final app = await _openDatetime(
          tester,
          storeSettings: withRules(
            BookingRules.defaults.copyWith(sameDayCutoffHours: 3),
          ),
        );
        await app.tap(WeekTableKeys.cell(today, const JstTime(12, 30)));
        expect(_selectedText(tester), isNot('未選択'));

        app.clock.current = today.at(const JstTime(9, 30));
        await tester.pump(const Duration(minutes: 30));
        await tester.pumpAndSettle();
        await _revealTableBody(tester);

        expect(mark(tester, today, const JstTime(12, 30)), '−');
        expect(mark(tester, today, const JstTime(13, 0)), '◎');
        expect(_selectedText(tester), '未選択');
      },
    );

    testWidgets('締切のタイマーが時計より少し早く鳴っても、そのあとの締切の時刻に「−」になる（PR #130 のレビュー）', (
      tester,
    ) async {
      // 9:00 に開くと、12:30 の締切 9:30 にタイマーを仕掛ける。
      final app = await _openDatetime(
        tester,
        storeSettings: withRules(
          BookingRules.defaults.copyWith(sameDayCutoffHours: 3),
        ),
      );

      // タイマーは鳴ったが、時計（clockProvider）はまだ 9:29:59。12:30 は予約できる。
      app.clock.current = today
          .at(const JstTime(9, 29))
          .add(
            const Duration(seconds: 59),
          );
      await tester.pump(const Duration(minutes: 30));
      await tester.pumpAndSettle();
      await _revealTableBody(tester);
      expect(mark(tester, today, const JstTime(12, 30)), '◎');

      // 時計が 9:30 になるまでに、仕掛け直したタイマーが鳴る。
      app.clock.current = today.at(const JstTime(9, 30));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(mark(tester, today, const JstTime(12, 30)), '−');
    });

    testWidgets('締切までの待ち時間は、期間を求めた時刻ではなく、今の時計から数える（PR #130 のレビュー）', (
      tester,
    ) async {
      // 9:00 に開いて、期間を求めた。空き枠の判定が届くのが 9:10 になったとしても、
      // 9:30 の締切に鳴る（9:40 に遅れない）。
      final availability = FakeAvailabilityRepository()..occupied.hold = true;
      final app = await _openDatetime(
        tester,
        storeSettings: withRules(
          BookingRules.defaults.copyWith(sameDayCutoffHours: 3),
        ),
        availability: availability,
        settle: false,
      );
      app.clock.current = today.at(const JstTime(9, 10));
      availability.occupied.release();
      await tester.pumpAndSettle();
      await _revealTableBody(tester);
      expect(mark(tester, today, const JstTime(12, 30)), '◎');

      app.clock.current = today.at(const JstTime(9, 30));
      await tester.pump(const Duration(minutes: 20));
      await tester.pumpAndSettle();

      expect(mark(tester, today, const JstTime(12, 30)), '−');
    });

    testWidgets('2 週目を出している間に、スタッフが当日予約を受け付けないようにしても、2 週目のまま（PR #130 のレビュー）', (
      tester,
    ) async {
      final storeSettings = withRules(
        BookingRules.defaults.copyWith(sameDayCutoffHours: 3),
      );
      final app = await _openDatetime(tester, storeSettings: storeSettings);
      // 今日（11/12）からの表なので、2 週目は 11/19〜11/25。
      await app.tap(DatetimeSelectionKeys.nextWeek);
      expect(_header(const JstDate(2026, 11, 19)), findsOneWidget);

      storeSettings.bookingRules.emit(BookingRules.defaults);
      await tester.pumpAndSettle();

      // 受け付けないときも表は今日からなので、2 週目（11/19〜11/25）のまま。1 週目には
      // 戻らない。
      expect(_header(const JstDate(2026, 11, 19)), findsOneWidget);
      expect(_header(const JstDate(2026, 11, 13)), findsNothing);
      expect(_enabled(tester, DatetimeSelectionKeys.previousWeek), isTrue);
    });

    testWidgets('設定を読めないときは、既定の値で表を作らず、「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.bookingRules.error = Exception('unavailable');
      final app = await _openDatetime(tester, storeSettings: storeSettings);

      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      expect(find.byType(WeekTable), findsNothing);

      storeSettings.bookingRules.error = null;
      await app.tap(AsyncSectionKeys.retry);

      expect(find.byType(WeekTable), findsOneWidget);
    });

    testWidgets('予約枠の間隔が 60 分なら時刻の行は 1 時間おきで、開いている間に 30 分に戻すと 30 分おきになる', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository(
        rules: BookingRules.defaults.copyWith(slotIntervalMinutes: 60),
      );
      await _openDatetime(tester, storeSettings: storeSettings);
      expect(_cell(_friday, _ten), findsOneWidget);
      expect(_cell(_friday, const JstTime(10, 30)), findsNothing);
      expect(_cell(_friday, const JstTime(11, 0)), findsOneWidget);

      storeSettings.bookingRules.emit(BookingRules.defaults);
      await tester.pumpAndSettle();

      expect(_cell(_friday, const JstTime(10, 30)), findsOneWidget);
    });

    testWidgets('開いている間にスタッフが当日予約を受け付けるようにすると、今日の電話の印が ◎ になる', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      await _openDatetime(tester, storeSettings: storeSettings);
      await _revealTableBody(tester);
      expect(_isPhone(tester, today, const JstTime(12, 0)), isTrue);

      storeSettings.bookingRules.emit(
        BookingRules.defaults.copyWith(sameDayCutoffHours: 1),
      );
      await tester.pumpAndSettle();

      expect(_isPhone(tester, today, const JstTime(12, 0)), isFalse);
      expect(mark(tester, today, const JstTime(12, 0)), '◎');
    });
  });

  group('当日予約を受け付けないときの今日の列（お電話で受ける）', () {
    // 既定の今は 2026-11-12（木）9:00。今日は 10:00〜19:00 に営業する。
    const noon = JstTime(12, 0);

    Finder inDialog(String text) =>
        find.descendant(of: find.byType(AppDialog), matching: find.text(text));

    /// 今日の [time] の電話の印を押して、ダイアログを開く。
    Future<void> openCallDialog(
      WidgetTester tester,
      AppHarness app,
      JstTime time,
    ) async {
      await _revealTableBody(tester);
      await app.tap(WeekTableKeys.cell(_today, time));
    }

    testWidgets('見出しは曜日の代わりに「今日」を sub の色で出し、ほかの列は曜日のまま', (tester) async {
      await _openDatetime(tester);

      expect(
        find.descendant(of: _header(_today), matching: find.text('今日')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _header(_today), matching: find.text('木')),
        findsNothing,
      );
      expect(
        find.descendant(of: _header(_today), matching: find.text('11/12')),
        findsOneWidget,
      );
      expect(_headerTextColor(tester, _today), AppColors.sub);
      // 読み上げでも「今日」と分かる。ほかの列は日付だけ。
      expect(
        tester.getSemantics(_header(_today)),
        isSemantics(label: '今日、11月12日（木）'),
      );
      expect(
        tester.getSemantics(_header(_friday)),
        isSemantics(label: '11月13日（金）'),
      );
      expect(
        find.descendant(of: _header(_friday), matching: find.text('金')),
        findsOneWidget,
      );
      expect(find.text('今日'), findsOneWidget);
    });

    testWidgets('今日の空いている枠は電話の印で、読み上げは「空きがあります。当日のご予約はお電話で」', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _openDatetime(
        tester,
        availability: FakeAvailabilityRepository()..book(_today.at(noon), 60),
      );
      await _revealTableBody(tester);

      expect(_isPhone(tester, _today, _ten), isTrue);
      expect(
        tester.getSemantics(_cell(_today, _ten)),
        isSemantics(
          label: '11月12日（木）10:00、空きがあります。当日のご予約はお電話で',
          isButton: true,
          hasTapAction: true,
        ),
      );
      // 予約済みの枠は ×、翌日からの枠は ◎ のまま。
      expect(_isPhone(tester, _today, noon), isFalse);
      expect(_markText(tester, _today, noon), '×');
      expect(_isPhone(tester, _friday, _ten), isFalse);
      expect(_markText(tester, _friday, _ten), '◎');
      semantics.dispose();
    });

    testWidgets('電話の印を押すと、メニューと時間と一言を出したダイアログを開き、日時は選ばない', (
      tester,
    ) async {
      final app = await _openDatetime(tester);

      await openCallDialog(tester, app, const JstTime(14, 0));

      expect(find.byType(AppDialog), findsOneWidget);
      for (final text in [
        '当日のご予約は、\nお電話で承ります',
        'お電話で、下のメニューとご希望の時間をお伝えください。',
        'メニュー',
        '全身整体（60分）',
        'ご希望の時間',
        '11月12日（木）14:00〜',
        '空き状況は、お電話の時点で変わっていることがあります。',
        '電話する 00-0000-0000',
        '閉じる',
      ]) {
        expect(inDialog(text), findsOneWidget, reason: text);
      }
      expect(app.location, '/reserve/datetime');
      expect(app.container.read(reservationFlowProvider).startAt, isNull);
    });

    testWidgets('「閉じる」で、電話をかけずに閉じ、日時は未選択のまま', (tester) async {
      final app = await _openDatetime(tester);
      await openCallDialog(tester, app, _ten);

      await app.tap(DatetimeSelectionKeys.callDialogClose);

      expect(find.byType(AppDialog), findsNothing);
      expect(app.urlOpener.opened, isEmpty);
      expect(_selectedText(tester), '未選択');
      expect(_enabled(tester, DatetimeSelectionKeys.next), isFalse);
      expect(app.container.read(reservationFlowProvider).startAt, isNull);
    });

    testWidgets('「電話する」で、店舗の電話番号の tel: の URL を開き、日時は未選択のまま', (
      tester,
    ) async {
      final app = await _openDatetime(tester);
      await openCallDialog(tester, app, _ten);

      await app.tap(DatetimeSelectionKeys.callDialogCall);

      expect(find.byType(AppDialog), findsNothing);
      expect(app.urlOpener.opened, [Uri.parse('tel:0000000000')]);
      expect(_selectedText(tester), '未選択');
      expect(app.location, '/reserve/datetime');
    });

    testWidgets('今日の × と − は、押しても何もしない', (tester) async {
      // 日本時間 12:10。今日の 12:00 より前は −、14:00 は予約済みで ×。
      final app = await _openDatetime(
        tester,
        now: DateTime.utc(2026, 11, 12, 3, 10),
        availability: FakeAvailabilityRepository()
          ..book(_today.at(const JstTime(14, 0)), 60),
      );
      await _revealTableBody(tester);
      expect(_markText(tester, _today, noon), '−');
      expect(_markText(tester, _today, const JstTime(14, 0)), '×');

      for (final time in [noon, const JstTime(14, 0)]) {
        await tester.tap(_cell(_today, time));
        await tester.pumpAndSettle();
        expect(find.byType(AppDialog), findsNothing);
      }
      expect(app.urlOpener.opened, isEmpty);
      expect(_selectedText(tester), '未選択');
    });

    testWidgets('凡例の「空きあり（お電話で）」は、今日を含む週だけに出す', (tester) async {
      final app = await _openDatetime(tester);

      expect(
        find.byKey(DatetimeSelectionKeys.legendCallToBook),
        findsOneWidget,
      );
      expect(find.text('空きあり（お電話で）'), findsOneWidget);

      await app.tap(DatetimeSelectionKeys.nextWeek);
      expect(find.byKey(DatetimeSelectionKeys.legendCallToBook), findsNothing);

      await app.tap(DatetimeSelectionKeys.previousWeek);
      expect(
        find.byKey(DatetimeSelectionKeys.legendCallToBook),
        findsOneWidget,
      );
    });

    testWidgets('開いたまま電話の印の開始時刻になると、その枠を「−」にする', (tester) async {
      // 9:00 に開くと、今日の 10:00 の開始時刻にタイマーを仕掛ける。
      final app = await _openDatetime(tester);
      await _revealTableBody(tester);
      expect(_isPhone(tester, _today, _ten), isTrue);

      app.clock.current = _today.at(_ten);
      await tester.pump(const Duration(hours: 1));
      await tester.pumpAndSettle();
      await _revealTableBody(tester);

      expect(_markText(tester, _today, _ten), '−');
      expect(_isPhone(tester, _today, const JstTime(10, 30)), isTrue);

      // 次は 10:30 に「−」になる。
      app.clock.current = _today.at(const JstTime(10, 30));
      await tester.pump(const Duration(minutes: 30));
      await tester.pumpAndSettle();

      expect(_markText(tester, _today, const JstTime(10, 30)), '−');
      expect(_isPhone(tester, _today, const JstTime(11, 0)), isTrue);
    });

    testWidgets('当日予約を受け付ける（開始2時間前）ときは、電話の印・「今日」の見出し・凡例を出さない', (
      tester,
    ) async {
      await _openDatetime(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          rules: BookingRules.defaults.copyWith(sameDayCutoffHours: 2),
        ),
      );
      await _revealTableBody(tester);

      expect(find.byType(WeekTable), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(WeekTable),
          matching: find.byType(AppIcon),
        ),
        findsNothing,
      );
      expect(find.byKey(DatetimeSelectionKeys.legendCallToBook), findsNothing);
      expect(
        find.descendant(of: _header(_today), matching: find.text('木')),
        findsOneWidget,
      );
      expect(find.text('今日'), findsNothing);
      // 9:00 の 2 時間後の 11:00 より後の枠は ◎。
      expect(_markText(tester, _today, const JstTime(11, 30)), '◎');
    });
  });

  group('空きがないとき', () {
    testWidgets('その 7 日に ○ がないとき、表を出したまま「この週は空きがありません」', (tester) async {
      // 最初の週（今日から 7 日）を、今日の分（電話の印）も含めて埋める。
      final availability = FakeAvailabilityRepository();
      for (var i = -1; i < 6; i++) {
        availability.book(_friday.addDays(i).at(_ten), 9 * 60);
      }
      final app = await _openDatetime(tester, availability: availability);

      expect(find.text('この週は空きがありません'), findsOneWidget);
      expect(find.text('現在予約できる日がありません'), findsNothing);
      expect(_cell(_friday, _ten), findsOneWidget);
      final messageBottom = tester.getBottomLeft(
        find.byKey(DatetimeSelectionKeys.noAvailabilityThisWeek),
      );
      expect(
        messageBottom.dy,
        lessThanOrEqualTo(tester.getTopLeft(find.byType(WeekTable)).dy),
      );

      // 次の週には ○ があるので、案内は消える。
      await app.tap(DatetimeSelectionKeys.nextWeek);
      expect(find.text('この週は空きがありません'), findsNothing);
    });

    testWidgets('その 7 日の空きが今日の電話の印だけのときは「この週は空きがありません」を出さない', (
      tester,
    ) async {
      final availability = FakeAvailabilityRepository();
      for (var i = 0; i < 6; i++) {
        availability.book(_friday.addDays(i).at(_ten), 9 * 60);
      }
      await _openDatetime(tester, availability: availability);

      expect(find.text('この週は空きがありません'), findsNothing);
      expect(
        find.byKey(DatetimeSelectionKeys.legendCallToBook),
        findsOneWidget,
      );
    });

    testWidgets('予約できる期間の全部で ○ がなくても、今日の電話の印がある週では「現在予約できる日がありません」を出さない', (
      tester,
    ) async {
      // 明日から最後の週の終わりまで、すべて臨時休業日にする（今日だけ営業する）。
      await _openDatetime(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          closedDates: {for (var i = 1; i <= 35; i++) _today.addDays(i)},
        ),
      );

      expect(
        find.descendant(
          of: _cell(_today, _ten),
          matching: find.byType(AppIcon),
        ),
        findsOneWidget,
      );
      expect(find.text('現在予約できる日がありません'), findsNothing);
      expect(find.text('この週は空きがありません'), findsNothing);
      expect(
        find.byKey(DatetimeSelectionKeys.legendCallToBook),
        findsOneWidget,
      );

      // 電話の印のない次の週では、予約できる日がないことを出す。
      await tester.tap(find.byKey(DatetimeSelectionKeys.nextWeek));
      await tester.pumpAndSettle();
      expect(find.text('現在予約できる日がありません'), findsOneWidget);
      expect(find.byKey(DatetimeSelectionKeys.legendCallToBook), findsNothing);
    });

    testWidgets('期間の全部で ○ がないとき「現在予約できる日がありません」', (tester) async {
      await _openDatetime(
        tester,
        storeSettings: FakeStoreSettingsRepository(
          hours: BusinessHours.allClosed,
        ),
      );

      expect(find.text('現在予約できる日がありません'), findsOneWidget);
      expect(find.text('この週は空きがありません'), findsNothing);
      // 営業する日のない週は、行を出さない。
      expect(find.byType(WeekTable), findsOneWidget);
      expect(_cell(_friday, _ten), findsNothing);
    });

    testWidgets('予約を受け付ける担当者がいないときも「現在予約できる日がありません」', (tester) async {
      await _openDatetime(
        tester,
        availability: FakeAvailabilityRepository(staffMember: null),
      );

      expect(find.text('現在予約できる日がありません'), findsOneWidget);
    });
  });

  group('読み込み', () {
    testWidgets('読み込み中は表の部分に進行表示を出す', (tester) async {
      final availability = FakeAvailabilityRepository()..occupied.hold = true;
      await _openDatetime(tester, availability: availability, settle: false);

      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
      expect(find.byType(WeekTable), findsNothing);
      expect(
        find.text('全身整体（60分）'),
        findsOneWidget,
        reason: 'メニューの欄は出したまま',
      );
      expect(find.text('予約できます'), findsOneWidget, reason: '凡例は出したまま');

      availability.occupied.release();
      await tester.pumpAndSettle();
      expect(find.byKey(AsyncSectionKeys.loading), findsNothing);
      expect(find.byType(WeekTable), findsOneWidget);
    });

    testWidgets('失敗したら表の部分に「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.businessHours.error = Exception('offline');
      final app = await _openDatetime(tester, storeSettings: storeSettings);

      expect(find.text('読み込めませんでした'), findsOneWidget);
      expect(find.byType(WeekTable), findsNothing);
      expect(
        find.text('全身整体（60分）'),
        findsOneWidget,
        reason: '画面全体は切り替えない',
      );

      storeSettings.businessHours.error = null;
      final listened = storeSettings.businessHours.listenCount;
      await app.tap(AsyncSectionKeys.retry);

      expect(find.text('読み込めませんでした'), findsNothing);
      expect(find.byType(WeekTable), findsOneWidget);
      expect(storeSettings.businessHours.listenCount, listened + 1);
    });

    testWidgets('枠を選んだあとに空き枠の読み込みに失敗したら、失敗の表示にし、選んでいないことにする', (
      tester,
    ) async {
      final storeSettings = FakeStoreSettingsRepository();
      final app = await _openDatetime(tester, storeSettings: storeSettings);
      await app.tap(WeekTableKeys.cell(_friday, _ten));
      expect(_enabled(tester, DatetimeSelectionKeys.next), isTrue);

      storeSettings.businessHours.emitError(Exception('offline'));
      await tester.pumpAndSettle();

      expect(find.text('読み込めませんでした'), findsOneWidget);
      expect(_enabled(tester, DatetimeSelectionKeys.next), isFalse);
    });

    testWidgets('担当者が替わったら、新しい担当者の占有の記録が届くまで読み込み中にする（前の担当者の記録で ◎ を出さない）', (
      tester,
    ) async {
      final availability = FakeAvailabilityRepository();
      await _openDatetime(tester, availability: availability);
      expect(find.byType(WeekTable), findsOneWidget);
      final watchedBefore = availability.watchedStaffMemberIds.length;

      availability.occupied.hold = true;
      availability.staff.emit(
        const StaffMember(id: 'fukuincho', displayName: '副院長'),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
      expect(find.byType(WeekTable), findsNothing);
      // 担当者が替わってから読み始めた記録（最初に開いたホームも今日の分を読むので、
      // 開いたあとの分だけを比べる。ホームは見えていない間は読み直さない）。
      expect(availability.watchedStaffMemberIds.sublist(watchedBefore), [
        'fukuincho',
      ]);

      availability.occupied.release();
      await tester.pumpAndSettle();
      expect(find.byType(WeekTable), findsOneWidget);
    });

    testWidgets('週を切り替えても読み直さない', (tester) async {
      final storeSettings = FakeStoreSettingsRepository();
      final availability = FakeAvailabilityRepository();
      final app = await _openDatetime(
        tester,
        storeSettings: storeSettings,
        availability: availability,
      );

      // 最初に開くホームも営業時間と休業日を読むので、日時選択を開いたあとの
      // 回数と比べる。
      int hoursListened() => storeSettings.businessHours.listenCount;
      int closedListened() => storeSettings.closed.listenCount;
      final (hours, closed) = (hoursListened(), closedListened());
      // ホームは今日の占有の記録も読むので、担当者と占有の記録も同じく比べる。
      final staffListened = availability.staff.listenCount;
      final occupiedListened = availability.occupied.listenCount;
      final watchedStaff = [...availability.watchedStaffMemberIds];

      await app.tap(DatetimeSelectionKeys.nextWeek);
      await app.tap(DatetimeSelectionKeys.nextWeek);
      await app.tap(DatetimeSelectionKeys.previousWeek);

      expect(find.byKey(AsyncSectionKeys.loading), findsNothing);
      expect(hoursListened(), hours);
      expect(closedListened(), closed);
      expect(availability.staff.listenCount, staffListened);
      expect(availability.occupied.listenCount, occupiedListened);
      expect(availability.watchedStaffMemberIds, watchedStaff);
    });
  });

  group('画面の大きさ', () {
    testWidgets('幅 390px・文字の大きさ 1.3 倍でも、横スクロールなしで収まり、見出しと印が重ならない', (
      tester,
    ) async {
      await _openDatetime(tester, textScale: 1.3);

      expect(tester.takeException(), isNull);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              axisDirectionToAxis(widget.axisDirection) == Axis.horizontal,
        ),
        findsNothing,
      );
      final table = tester.getRect(find.byType(WeekTable));
      expect(table.left, greaterThanOrEqualTo(0));
      expect(table.right, lessThanOrEqualTo(390));

      for (var i = 0; i < 7; i++) {
        final date = _today.addDays(i);
        final header = tester.getRect(_header(date));
        expect(header.right, lessThanOrEqualTo(table.right));
        final texts = find.descendant(
          of: _header(date),
          matching: find.byType(RichText),
        );
        final weekday = tester.getRect(texts.at(0));
        final day = tester.getRect(texts.at(1));
        expect(weekday.bottom, lessThanOrEqualTo(day.top + 0.01));
        for (final rect in [weekday, day]) {
          expect(rect.left, greaterThanOrEqualTo(header.left - 0.01));
          expect(rect.right, lessThanOrEqualTo(header.right + 0.01));
        }
        final cell = tester.getRect(_cell(date, _ten));
        // 今日の列は電話の印、ほかの列は文字の印。
        final mark = tester.getRect(
          find
              .descendant(
                of: _cell(date, _ten),
                matching: find.byWidgetPredicate(
                  (widget) => widget is RichText || widget is AppIcon,
                ),
              )
              .first,
        );
        expect(cell.contains(mark.topLeft), isTrue);
        expect(
          cell.contains(mark.bottomRight - const Offset(0.01, 0.01)),
          isTrue,
        );
      }
    });

    testWidgets('表は営業時間のすべての行を出し、表の中ではスクロールせず、本文全体のスクロールで最後の行まで出せる', (
      tester,
    ) async {
      await _openDatetime(tester);
      // 10:00〜18:30 の 30 分ごとの 18 行が、すべて表にある。
      for (var minutes = 10 * 60; minutes <= 18 * 60 + 30; minutes += 30) {
        expect(
          _cell(_friday, JstTime(minutes ~/ 60, minutes % 60)),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(
          of: find.byType(WeekTable),
          matching: find.byType(Scrollable),
        ),
        findsNothing,
        reason: '表の中だけのスクロールはない',
      );

      final headerBefore = tester.getRect(_header(_friday));
      await tester.drag(
        find.byKey(DatetimeSelectionKeys.body),
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();

      final body = _bodyPosition(tester);
      expect(body.pixels, body.maxScrollExtent);
      expect(
        tester.getRect(_header(_friday)).top,
        lessThan(headerBefore.top),
        reason: '見出しの行も本文と一緒に動く',
      );
      final last = _cell(_friday, const JstTime(18, 30));
      expect(
        tester.getRect(last).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(BookingActionBar)).top),
      );
      // 同じ行の時刻の列は、ます目と同じ高さで、表の左端に出る。
      final time = tester.getRect(find.text('18:30'));
      expect(time.center.dy, closeTo(tester.getRect(last).center.dy, 1));
      expect(time.left, lessThan(tester.getRect(last).left));
    });
    testWidgets('通知が出ている間も、表のいちばん下の行と、表の下の電話番号を通知の上に出して押せる（#56）', (
      tester,
    ) async {
      // 枠の競合で予約できなかったときは、通知を出して日時の表に戻る（要件 31）。
      final app = await _openDatetime(tester);
      showAppSnackBar(
        tester.element(find.byType(WeekTable)),
        'この時間は他の予約が入りました。別の時間をお選びください',
        kind: AppToastKind.error,
      );
      await tester.pumpAndSettle();
      final snackBarTop = tester.getRect(find.byType(SnackBar)).top;
      final bar = tester.getRect(find.byType(BookingActionBar));
      expect(
        tester.getRect(find.byType(SnackBar)).bottom,
        lessThanOrEqualTo(bar.top),
        reason: '通知は下の欄（「確認画面へ」）の上に出る（#53）',
      );

      // 本文を最後までスクロールすると、表のいちばん下の行と電話番号も通知の
      // 上に出て押せる。
      await tester.drag(
        find.byKey(DatetimeSelectionKeys.body),
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      final phone = find.byKey(DatetimeSelectionKeys.phoneLink);
      expect(tester.getRect(phone).bottom, lessThanOrEqualTo(snackBarTop));
      expect(
        snackBarTop - tester.getRect(phone).bottom,
        closeTo(14, 0.01),
        reason: '下の欄のぶんと通知の高さの余白が二重にならず、本文の下の余白 14 だけ空く',
      );
      final last = _cell(_friday, const JstTime(18, 0));
      expect(tester.getRect(last).bottom, lessThanOrEqualTo(snackBarTop));
      await tester.tap(last);
      await tester.pumpAndSettle();

      expect(
        app.container.read(reservationFlowProvider).startAt,
        _friday.at(const JstTime(18, 0)),
      );
    });

    for (final (size, textScale) in const [
      (Size(844, 390), 1.0),
      (Size(667, 375), 1.0),
      (Size(667, 375), 1.3),
    ]) {
      testWidgets(
        '縦の短い画面（$size・文字 $textScale 倍）でもはみ出さず、表の上をなぞって当日の案内まで出せる（#60）',
        (
          tester,
        ) async {
          final app = await _openDatetime(
            tester,
            size: size,
            textScale: textScale,
          );
          expect(tester.takeException(), isNull);
          expect(_bodyPosition(tester).maxScrollExtent, greaterThan(0));
          _expectTableShowsAllRows(tester);

          // 表の上をなぞると、本文全体が動く（表の中だけは動かない）。
          await _revealTableBody(tester);
          await tester.dragFrom(
            _visibleCenter(tester, find.byKey(WeekTableKeys.body)),
            const Offset(0, -3000),
          );
          await tester.pumpAndSettle();
          final body = _bodyPosition(tester);
          expect(body.pixels, body.maxScrollExtent);
          final phone = find.byKey(DatetimeSelectionKeys.phoneLink);
          expect(
            tester.getRect(phone).bottom,
            lessThanOrEqualTo(
              tester.getRect(find.byType(BookingActionBar)).top,
            ),
          );
          await tester.tap(phone);
          await tester.pumpAndSettle();
          expect(app.urlOpener.opened, hasLength(1));

          // 上になぞると、本文全体がいちばん上に戻る。
          await _revealTableBody(tester);
          await tester.dragFrom(
            _visibleCenter(tester, find.byKey(WeekTableKeys.body)),
            const Offset(0, 3000),
          );
          await tester.pumpAndSettle();
          expect(_bodyPosition(tester).pixels, 0);
          expect(
            tester.getRect(find.byKey(DatetimeSelectionKeys.yearMonth)).top,
            greaterThanOrEqualTo(
              tester.getRect(find.byType(AppTopBar)).bottom,
            ),
          );

          // 表の行を見て選べる（下の欄に隠れているときは、見える所まで動かす）。
          final cell = _cell(_friday, _ten);
          await tester.ensureVisible(cell);
          await tester.pumpAndSettle();
          await tester.tap(cell);
          await tester.pumpAndSettle();
          await app.tap(DatetimeSelectionKeys.next);
          expect(app.location, '/reserve/confirm');
        },
      );
    }

    testWidgets('縦の短い画面で、表の上でマウスのホイールを回すと、本文全体が動く（#60）', (
      tester,
    ) async {
      await _openDatetime(tester, size: const Size(844, 390));
      await _revealTableBody(tester);
      final pointer = TestPointer(1, PointerDeviceKind.mouse)
        ..hover(_visibleCenter(tester, find.byKey(WeekTableKeys.body)));
      for (var i = 0; i < 20; i++) {
        await tester.sendEventToBinding(pointer.scroll(const Offset(0, 200)));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      final body = _bodyPosition(tester);
      expect(body.pixels, body.maxScrollExtent);
    });

    // 667×375 では、下の欄（「確認画面へ」）・下のタブ・通知で本文が
    // ほぼ隠れ、なぞる所が残らないので、ここでは見ない（はみ出さないことは、
    // 上の「縦の短い画面」のテストで見ている）。
    for (final size in const [Size(390, 500), Size(844, 390)]) {
      testWidgets('縦の短い画面（$size）で通知が出ている間も、はみ出さず、電話番号まで通知の上に出せる（#56・#60）', (
        tester,
      ) async {
        await _openDatetime(tester, size: size);
        showAppSnackBar(
          tester.element(find.byType(WeekTable)),
          'この時間は他の予約が入りました。別の時間をお選びください',
          kind: AppToastKind.error,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _expectTableShowsAllRows(tester);

        if (size.height > 400) {
          await tester.dragFrom(
            _visibleCenter(tester, find.byKey(DatetimeSelectionKeys.body)),
            const Offset(0, -3000),
          );
        } else {
          // 844×390 では、本文の見えている所（上部のバーの下から下の欄の上まで、65）を、
          // 2 行に折り返したトースト（デザイン案の高さ 52 以上と上下の空き、73）が
          // すべて覆い、なぞる所が残らない。トーストが出ている 3 秒間は本文を操作できない
          // （前の通知でも見えていたのは 2 だけだった。PR #116 で了承済み）。
          // いちばん下まで動かしたときの位置を見たいので、本文の位置を直接いちばん下にする。
          final body = _bodyPosition(tester);
          body.jumpTo(body.maxScrollExtent);
        }
        await tester.pumpAndSettle();
        final snackBarTop = tester.getRect(find.byType(SnackBar)).top;
        final phone = find.byKey(DatetimeSelectionKeys.phoneLink);
        expect(snackBarTop - tester.getRect(phone).bottom, closeTo(14, 0.01));
      });
    }

    testWidgets('縦の短い画面で、空きなしの案内が出ても、表はすべての行を並べる', (
      tester,
    ) async {
      // 最初の週（今日から 7 日）を、今日の分（電話の印）も含めて埋める。
      final availability = FakeAvailabilityRepository();
      for (var i = -1; i < 6; i++) {
        availability.book(_friday.addDays(i).at(_ten), 9 * 60);
      }
      await _openDatetime(
        tester,
        availability: availability,
        size: const Size(844, 390),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('この週は空きがありません'), findsOneWidget);
      _expectTableShowsAllRows(tester);
    });

    testWidgets('縦の短い画面で、読み込み中・失敗の表示でもはみ出さず、電話番号まで出せる（#60）', (
      tester,
    ) async {
      Future<void> expectPhoneReachable() async {
        expect(tester.takeException(), isNull);
        await tester.dragFrom(
          _visibleCenter(tester, find.byKey(DatetimeSelectionKeys.body)),
          const Offset(0, -3000),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(
          tester.getRect(find.byKey(DatetimeSelectionKeys.phoneLink)).bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(BookingActionBar)).top),
        );
      }

      final loading = FakeAvailabilityRepository()..occupied.hold = true;
      await _openDatetime(
        tester,
        availability: loading,
        size: const Size(844, 390),
        settle: false,
      );
      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
      await expectPhoneReachable();
      await tester.pumpWidget(const SizedBox.shrink());

      final storeSettings = FakeStoreSettingsRepository();
      storeSettings.businessHours.error = Exception('offline');
      await _openDatetime(
        tester,
        storeSettings: storeSettings,
        size: const Size(844, 390),
      );
      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      await expectPhoneReachable();
    });
  });

  group('予約の流れ', () {
    testWidgets('1 つ前の画面に戻ったとき、選んだ内容が保持されている', (tester) async {
      final app = await _openDatetime(tester);
      await app.tap(DatetimeSelectionKeys.nextWeek);
      const date = JstDate(2026, 11, 20);
      await _choose(app, date, _ten);
      expect(app.location, '/reserve/confirm');

      await _back(tester);

      expect(app.location, '/reserve/datetime');
      expect(find.text('全身整体（60分）'), findsOneWidget);
      expect(_header(date), findsOneWidget, reason: '選んだ日の週のまま');
      expect(_selectedText(tester), '11月20日（金）10:00〜');
      final draft = app.container.read(reservationFlowProvider);
      expect(draft.menu?.id, 'zenshin-60');
      expect(draft.startAt, date.at(_ten));

      await _back(tester);
      expect(app.location, '/reserve');
    });

    testWidgets('「マイページ」タブに移ってから「予約する」タブに戻ると、メニュー選択からやり直しになる', (
      tester,
    ) async {
      final app = await _openDatetime(tester);

      await app.tap(AppTabKeys.customerMypage);
      await app.tap(AppTabKeys.customerReserve);

      expect(app.location, '/reserve');
      expect(find.byType(MenuSelectionPage), findsOneWidget);
      expect(find.byType(DatetimeSelectionPage), findsNothing);
      expect(
        app.container.read(reservationFlowProvider),
        const ReservationDraft(),
      );
    });

    testWidgets('ログアウトすると選択が消え、次の人は前の人の選択で先の画面を開けない', (
      tester,
    ) async {
      final app = await _openDatetime(tester);
      await _choose(app, _friday, _ten);
      expect(app.location, '/reserve/confirm');

      app.auth.emit(null);
      await tester.pumpAndSettle();
      expect(app.location, '/welcome');
      app.auth.emit(
        const AuthUser(uid: 'c2', isAnonymous: true, displayName: 'ゲスト2'),
      );
      await tester.pumpAndSettle();

      expect(
        app.container.read(reservationFlowProvider),
        const ReservationDraft(),
      );
      await app.open('/reserve/confirm');
      expect(app.location, '/reserve');
    });

    testWidgets('選んでいた日時があれば、その日を含む週を開く', (tester) async {
      final app = await _openDatetime(tester);
      app.container
          .read(reservationFlowProvider.notifier)
          .selectStartAt(const JstDate(2026, 12, 1).at(_ten));
      await _back(tester);

      await app.tap(MenuSelectionKeys.next);

      expect(_header(const JstDate(2026, 11, 27)), findsOneWidget);
      expect(_header(_friday), findsNothing);
    });

    testWidgets('別のメニューを選び直すと、選んでいた日時は外れる', (tester) async {
      final app = await _openDatetime(tester);
      await _choose(app, _friday, _ten);
      await _back(tester);
      await _back(tester);

      await app.tap(MenuSelectionKeys.card('kata-kubi-30'));

      final draft = app.container.read(reservationFlowProvider);
      expect(draft.menu?.id, 'kata-kubi-30');
      expect(draft.startAt, isNull);
    });
  });
}
