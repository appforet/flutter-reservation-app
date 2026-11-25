import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_glass_tab_bar.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/reservation/domain/staff_member.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/selected_menu_banner.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_availability_repository.dart';
import '../../../support/fake_store_settings_repository.dart';

const _customer = AuthUser(uid: 'c1', isAnonymous: true, displayName: 'ゲスト');

// 既定の今日は 2026-11-12（木）。表は 13 日（金）〜19 日（木）、16 日（月）は定休日。
const _friday = JstDate(2026, 11, 13);
const _saturday = JstDate(2026, 11, 14);
const _sunday = JstDate(2026, 11, 15);
const _monday = JstDate(2026, 11, 16);
const _ten = JstTime(10, 0);

/// メニュー選択から [menuId] のカードを押して、日時選択を開く。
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
  );
  await app.open('/reserve');
  await tester.tap(find.byKey(MenuSelectionKeys.card(menuId)));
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
    tester.widget<ButtonStyleButton>(find.byKey(key)).onPressed != null;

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

/// 表が、見出しの行と 3 行ぶん以上の高さを保っている。
void _expectTableKeepsMinRows(WidgetTester tester) {
  final table = tester.getRect(find.byType(WeekTable));
  final header = tester.getRect(_header(_friday));
  final rowHeight = tester.getRect(_cell(_friday, _ten)).height;
  expect(
    table.height,
    greaterThanOrEqualTo(header.height + rowHeight * 3 - 0.01),
  );
}

/// [finder] のうち、上部バーと、浮いたタブバー（通知が出ていれば通知）の間に見えて
/// いる所の真ん中（どちらも本文の上に重なるので、そこをなぞると本文をなぞれない）。
Offset _visibleCenter(WidgetTester tester, Finder finder) {
  final visible = Rect.fromLTRB(
    0,
    tester.getRect(find.byType(AppBar)).bottom,
    tester.view.physicalSize.width,
    [
      tester.getRect(find.byType(AppGlassTabBar)).top,
      // 通知も本文の上に重なる。
      if (find.byType(SnackBar).evaluate().isNotEmpty)
        tester.getRect(find.byType(SnackBar)).top,
    ].reduce(math.min),
  );
  return tester.getRect(finder).intersect(visible).center;
}

/// 上部バーの「戻る」を押す（`tester.pageBack` は英語の見出し「Back」で探すので使えない）。
Future<void> _back(WidgetTester tester) async {
  await tester.tap(find.byType(BackButton));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('手順の表示と、選んだメニューの帯（名前・所要時間・料金）が上に出る', (tester) async {
    await _openDatetime(tester);

    expect(find.text('日時'), findsOneWidget);
    expect(find.text('全身整体'), findsOneWidget);
    expect(find.text('60分'), findsOneWidget);
    expect(find.text('6,000円（税込）'), findsOneWidget);
  });

  group('週の表', () {
    testWidgets('最初に翌日から 7 日の表が出る（当日は出ない）', (tester) async {
      await _openDatetime(tester);

      expect(_header(const JstDate(2026, 11, 12)), findsNothing);
      for (var i = 0; i < 7; i++) {
        expect(_header(_friday.addDays(i)), findsOneWidget);
      }
      expect(_yearMonth(tester), '2026年11月');
    });

    testWidgets('列の見出しは日付と曜日の 2 段で、土曜は青・日曜は赤', (tester) async {
      await _openDatetime(tester);

      expect(
        find.descendant(of: _header(_saturday), matching: find.text('14')),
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

    testWidgets('「前の週へ」「次の週へ」で 7 日ずつ動き、期間の外にしか動けない方向は押せない', (
      tester,
    ) async {
      final app = await _openDatetime(tester);
      const previous = DatetimeSelectionKeys.previousWeek;
      const next = DatetimeSelectionKeys.nextWeek;

      expect(_enabled(tester, previous), isFalse);
      expect(_enabled(tester, next), isTrue);

      await app.tap(next);
      expect(_header(const JstDate(2026, 11, 20)), findsOneWidget);
      expect(_header(_friday), findsNothing);
      expect(_enabled(tester, previous), isTrue);

      await app.tap(next);
      expect(_yearMonth(tester), '2026年11月〜12月');

      await app.tap(next);
      await app.tap(next);
      // 5 週目は 12-11〜12-17。30 日後（12-12）までが期間で、それより後は「-」。
      expect(_header(const JstDate(2026, 12, 11)), findsOneWidget);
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
      expect(_header(const JstDate(2026, 12, 4)), findsOneWidget);
    });

    testWidgets('年をまたぐ週は「2026年12月〜2027年1月」', (tester) async {
      // 日本時間 2026-12-25 0:00。最初の週は 12-26〜2027-01-01。
      await _openDatetime(tester, now: DateTime.utc(2026, 12, 24, 15));

      expect(_yearMonth(tester), '2026年12月〜2027年1月');
    });

    testWidgets('凡例と、当日の案内が表の下に出る', (tester) async {
      await _openDatetime(tester);

      for (final text in [
        '予約できます',
        '予約できません',
        '受け付けていません',
        '当日のご予約は、お電話でお問い合わせください',
        '00-0000-0000',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      final tableBottom = tester.getBottomLeft(find.byType(WeekTable)).dy;
      expect(
        tester.getTopLeft(find.text('予約できます')).dy,
        greaterThan(tableBottom),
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
    testWidgets('○ を押すと、その日時を選んで内容の確認に進む', (tester) async {
      final app = await _openDatetime(tester);

      await app.tap(WeekTableKeys.cell(_friday, _ten));

      expect(app.location, '/reserve/confirm');
      expect(
        app.container.read(reservationFlowProvider).startAt,
        _friday.at(_ten),
      );
    });

    testWidgets('- のますは、× のます（白）と見分けのつく灰色の地にする（#33 要件 35）', (
      tester,
    ) async {
      await _openDatetime(
        tester,
        availability: FakeAvailabilityRepository()..book(_friday.at(_ten), 60),
      );

      Color? backgroundOf(Finder cell) {
        final container = tester.widget<Container>(
          find.descendant(of: cell, matching: find.byType(Container)).first,
        );
        return (container.decoration! as BoxDecoration).color;
      }

      expect(backgroundOf(_cell(_friday, _ten)), AppColors.surface);
      expect(backgroundOf(_cell(_monday, _ten)), AppColors.line);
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

    testWidgets('読み上げ用の名前が「11月13日（金）10:00、予約できます」の形で、○ だけが押せる対象', (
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
          label: '11月16日（月）10:00、受け付けていません',
          isButton: false,
          hasTapAction: false,
        ),
      );
      semantics.dispose();
    });

    testWidgets('表示中に占有の記録が増えると、その ○ が × に変わる', (tester) async {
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
      // 60 分のメニューなので、9:30 の枠はなく、10:30 も重なって ×、11:00 は ○。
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

  testWidgets('○ をすばやく 2 回押しても、内容の確認は 1 枚だけ開く', (tester) async {
    final app = await _openDatetime(tester);

    await tester.tap(_cell(_friday, _ten));
    await tester.tap(_cell(_friday, const JstTime(11, 0)));
    await tester.pumpAndSettle();

    expect(app.location, '/reserve/confirm');
    expect(
      app.container.read(reservationFlowProvider).startAt,
      _friday.at(_ten),
    );
    await _back(tester);
    expect(app.location, '/reserve/datetime');
  });

  testWidgets('メニューのカードをすばやく 2 回押しても、日時選択は 1 枚だけ開く', (tester) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _customer),
    );
    await app.open('/reserve');

    await tester.tap(find.byKey(MenuSelectionKeys.card('zenshin-60')));
    await tester.tap(find.byKey(MenuSelectionKeys.card('zenshin-60')));
    await tester.pumpAndSettle();

    expect(app.location, '/reserve/datetime');
    await _back(tester);
    expect(app.location, '/reserve');
  });

  testWidgets('開いている間に日付が変わると、予約できる期間を求め直す（当日の列を ○ のまま残さない）', (
    tester,
  ) async {
    // 日本時間 2026-11-12 23:50。表は 13 日〜19 日。
    final app = await _openDatetime(
      tester,
      now: DateTime.utc(2026, 11, 12, 14, 50),
    );
    expect(_header(_friday), findsOneWidget);

    // 日本時間 11-13 0:00 を過ぎた。13 日は当日なので、表は 14 日からになる。
    app.clock.current = DateTime.utc(2026, 11, 12, 15, 0, 1);
    await tester.pump(const Duration(minutes: 10));
    await tester.pumpAndSettle();

    expect(_header(_friday), findsNothing);
    expect(_header(_saturday), findsOneWidget);
    expect(_cell(_friday, _ten), findsNothing);
  });

  group('空きがないとき', () {
    testWidgets('その 7 日に ○ がないとき、表を出したまま「この週は空きがありません」', (tester) async {
      final availability = FakeAvailabilityRepository();
      for (var i = 0; i < 7; i++) {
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
      expect(find.text('全身整体'), findsOneWidget, reason: 'メニューの帯は出したまま');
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
      expect(find.text('全身整体'), findsOneWidget, reason: '画面全体は切り替えない');

      storeSettings.businessHours.error = null;
      final listened = storeSettings.businessHours.listenCount;
      await app.tap(AsyncSectionKeys.retry);

      expect(find.text('読み込めませんでした'), findsNothing);
      expect(find.byType(WeekTable), findsOneWidget);
      expect(storeSettings.businessHours.listenCount, listened + 1);
    });

    testWidgets('担当者が替わったら、新しい担当者の占有の記録が届くまで読み込み中にする（前の担当者の記録で ○ を出さない）', (
      tester,
    ) async {
      final availability = FakeAvailabilityRepository();
      await _openDatetime(tester, availability: availability);
      expect(find.byType(WeekTable), findsOneWidget);

      availability.occupied.hold = true;
      availability.staff.emit(
        const StaffMember(id: 'fukuincho', displayName: '副院長'),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
      expect(find.byType(WeekTable), findsNothing);
      expect(availability.watchedStaffMemberIds, ['incho', 'fukuincho']);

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

      await app.tap(DatetimeSelectionKeys.nextWeek);
      await app.tap(DatetimeSelectionKeys.nextWeek);
      await app.tap(DatetimeSelectionKeys.previousWeek);

      expect(find.byKey(AsyncSectionKeys.loading), findsNothing);
      expect(hoursListened(), hours);
      expect(closedListened(), closed);
      expect(availability.staff.listenCount, 1);
      expect(availability.occupied.listenCount, 1);
      expect(availability.watchedStaffMemberIds, ['incho']);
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
        final date = _friday.addDays(i);
        final header = tester.getRect(_header(date));
        expect(header.right, lessThanOrEqualTo(table.right));
        final texts = find.descendant(
          of: _header(date),
          matching: find.byType(RichText),
        );
        final day = tester.getRect(texts.at(0));
        final weekday = tester.getRect(texts.at(1));
        expect(day.bottom, lessThanOrEqualTo(weekday.top + 0.01));
        for (final rect in [day, weekday]) {
          expect(rect.left, greaterThanOrEqualTo(header.left - 0.01));
          expect(rect.right, lessThanOrEqualTo(header.right + 0.01));
        }
        final cell = tester.getRect(_cell(date, _ten));
        final mark = tester.getRect(
          find.descendant(
            of: _cell(date, _ten),
            matching: find.byType(RichText),
          ),
        );
        expect(cell.contains(mark.topLeft), isTrue);
        expect(
          cell.contains(mark.bottomRight - const Offset(0.01, 0.01)),
          isTrue,
        );
      }
    });

    testWidgets('縦にスクロールしても、日付の見出しの行と時刻の列は画面に残る', (tester) async {
      await _openDatetime(tester);
      final headerBefore = tester.getRect(_header(_friday));
      final rowBefore = tester.getRect(_cell(_friday, const JstTime(14, 0)));

      await tester.drag(
        find.byKey(WeekTableKeys.body),
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();

      expect(tester.getRect(_header(_friday)), headerBefore);
      final rowAfter = tester.getRect(_cell(_friday, const JstTime(14, 0)));
      expect(rowAfter.top, lessThan(rowBefore.top));
      // 同じ行の時刻の列は、ます目と同じ高さで、表の左端に出たまま。
      final time = tester.getRect(find.text('14:00'));
      expect(time.center.dy, closeTo(rowAfter.center.dy, 1));
      expect(time.left, lessThan(rowAfter.left));
      expect(
        time.left,
        greaterThanOrEqualTo(tester.getRect(find.byType(WeekTable)).left),
      );
    });
    testWidgets('通知が出ている間も、表のいちばん下の行と、表の下の電話番号を通知の上に出して押せる（#56）', (
      tester,
    ) async {
      // 枠の競合で予約できなかったときは、通知を出して日時の表に戻る（要件 31）。
      final app = await _openDatetime(tester);
      // 通知がないときは、電話番号の下はタブバーの上まで 12 だけ空く。
      expect(
        tester.getRect(find.byType(AppGlassTabBar)).top -
            tester.getRect(find.byKey(DatetimeSelectionKeys.phoneLink)).bottom,
        12,
      );
      showAppSnackBar(
        tester.element(find.byType(WeekTable)),
        'この時間は他の予約が入りました。別の時間をお選びください',
        error: true,
      );
      await tester.pumpAndSettle();
      final snackBarTop = tester.getRect(find.byType(SnackBar)).top;
      final tabBar = tester.getRect(find.byType(AppGlassTabBar));
      expect(
        tester.getRect(find.byType(SnackBar)).bottom,
        lessThanOrEqualTo(tabBar.top),
        reason: '通知は浮いたタブバーの上に出る（#36）',
      );

      // 表の下の当日の案内の電話番号は、通知に隠れない。
      final phone = find.byKey(DatetimeSelectionKeys.phoneLink);
      expect(tester.getRect(phone).bottom, lessThanOrEqualTo(snackBarTop));
      expect(
        snackBarTop - tester.getRect(phone).bottom,
        12,
        reason: 'タブバーのぶんと通知の高さの余白が二重にならず、画面の下の余白 12 だけ空く',
      );

      // 表を最後までスクロールすると、いちばん下の行も通知の上に出て押せる。
      await tester.drag(
        find.byKey(WeekTableKeys.body),
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      final last = _cell(_friday, const JstTime(18, 0));
      expect(tester.getRect(last).bottom, lessThanOrEqualTo(snackBarTop));
      await tester.tap(last);
      await tester.pumpAndSettle();

      expect(app.location, '/reserve/confirm');
    });

    testWidgets('縦が足りるときは、本文全体はスクロールせず、表の中だけがスクロールする（#60）', (
      tester,
    ) async {
      await _openDatetime(tester);
      expect(_bodyPosition(tester).maxScrollExtent, 0);

      showAppSnackBar(
        tester.element(find.byType(WeekTable)),
        'この時間は他の予約が入りました。別の時間をお選びください',
        error: true,
      );
      await tester.pumpAndSettle();
      expect(_bodyPosition(tester).maxScrollExtent, 0, reason: '通知が出ても');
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
          _expectTableKeepsMinRows(tester);
          // 画像の読み込みの前後で、帯の高さが変わらない（画像のぶんを数えている）。
          expect(
            tester.getSize(find.byType(SelectedMenuBanner)).height,
            greaterThanOrEqualTo(64),
          );

          // 表の上をなぞると、表を下まで動かしたあと、本文全体が動く。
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
            lessThanOrEqualTo(tester.getRect(find.byType(AppGlassTabBar)).top),
          );
          await tester.tap(phone);
          await tester.pumpAndSettle();
          expect(app.urlOpener.opened, hasLength(1));

          // 上になぞると、表を上まで戻したあと、本文全体もいちばん上に戻る。
          await tester.dragFrom(
            _visibleCenter(tester, find.byKey(WeekTableKeys.body)),
            const Offset(0, 3000),
          );
          await tester.pumpAndSettle();
          expect(_bodyPosition(tester).pixels, 0);
          expect(
            tester.getRect(find.byKey(DatetimeSelectionKeys.yearMonth)).top,
            greaterThanOrEqualTo(tester.getRect(find.byType(AppBar)).bottom),
          );

          // 表の行を見て選べる。文字が大きいと、いちばん上ではタブバーに隠れる
          // ので、表の外をなぞって本文を少し下ろしてから押す。
          final cell = _cell(_friday, _ten);
          final hidden =
              tester.getCenter(cell).dy -
              (tester.getRect(find.byType(AppGlassTabBar)).top - 8);
          if (hidden > 0) {
            await tester.drag(
              find.byKey(DatetimeSelectionKeys.yearMonth),
              Offset(0, -hidden),
            );
            await tester.pumpAndSettle();
          }
          await tester.tap(cell);
          await tester.pumpAndSettle();
          expect(app.location, '/reserve/confirm');
        },
      );
    }

    testWidgets('縦の短い画面で、表の上でマウスのホイールを回すと、表の端のあとは本文全体が動く（#60）', (
      tester,
    ) async {
      await _openDatetime(tester, size: const Size(844, 390));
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

    for (final size in const [Size(390, 500), Size(844, 390), Size(667, 375)]) {
      testWidgets('縦の短い画面（$size）で通知が出ている間も、はみ出さず、電話番号まで通知の上に出せる（#56・#60）', (
        tester,
      ) async {
        await _openDatetime(tester, size: size);
        showAppSnackBar(
          tester.element(find.byType(WeekTable)),
          'この時間は他の予約が入りました。別の時間をお選びください',
          error: true,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _expectTableKeepsMinRows(tester);

        await tester.dragFrom(
          _visibleCenter(tester, find.byKey(DatetimeSelectionKeys.body)),
          const Offset(0, -3000),
        );
        await tester.pumpAndSettle();
        final snackBarTop = tester.getRect(find.byType(SnackBar)).top;
        final phone = find.byKey(DatetimeSelectionKeys.phoneLink);
        expect(snackBarTop - tester.getRect(phone).bottom, closeTo(12, 0.01));
      });
    }

    testWidgets('縦の短い画面で、空きなしの案内が出ても、表は見出しと 3 行ぶんの高さを保つ（#60）', (
      tester,
    ) async {
      final availability = FakeAvailabilityRepository();
      for (var i = 0; i < 7; i++) {
        availability.book(_friday.addDays(i).at(_ten), 9 * 60);
      }
      await _openDatetime(
        tester,
        availability: availability,
        size: const Size(844, 390),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('この週は空きがありません'), findsOneWidget);
      _expectTableKeepsMinRows(tester);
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
          lessThanOrEqualTo(tester.getRect(find.byType(AppGlassTabBar)).top),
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
      await app.tap(WeekTableKeys.cell(date, _ten));
      expect(app.location, '/reserve/confirm');

      await _back(tester);

      expect(app.location, '/reserve/datetime');
      expect(find.text('全身整体'), findsOneWidget);
      expect(_header(date), findsOneWidget, reason: '選んだ日の週のまま');
      final draft = app.container.read(reservationFlowProvider);
      expect(draft.menu?.id, 'zenshin-60');
      expect(draft.startAt, date.at(_ten));

      await _back(tester);
      expect(app.location, '/reserve');
    });

    testWidgets('「予約一覧」タブに移ってから「予約する」タブに戻ると、メニュー選択からやり直しになる', (
      tester,
    ) async {
      final app = await _openDatetime(tester);

      await app.tap(AppTabKeys.customerReservations);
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
      await app.tap(WeekTableKeys.cell(_friday, _ten));
      expect(app.location, '/reserve/confirm');

      app.auth.emit(null);
      await tester.pumpAndSettle();
      expect(app.location, '/login');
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

      await app.tap(MenuSelectionKeys.card('zenshin-60'));

      expect(_header(const JstDate(2026, 11, 27)), findsOneWidget);
      expect(_header(_friday), findsNothing);
    });

    testWidgets('別のメニューを選び直すと、選んでいた日時は外れる', (tester) async {
      final app = await _openDatetime(tester);
      await app.tap(WeekTableKeys.cell(_friday, _ten));
      await _back(tester);
      await _back(tester);

      await app.tap(MenuSelectionKeys.card('kata-kubi-30'));

      final draft = app.container.read(reservationFlowProvider);
      expect(draft.menu?.id, 'kata-kubi-30');
      expect(draft.startAt, isNull);
    });
  });
}
