// E2E テスト: ブラウザの「戻る」を、本物の履歴で押す（#247・#255）。
//
// 画面のテスト（test/）では、履歴への書き方（足すか置き換えるか）までしか確かめられ
// ないので、「完了のあとに、予約の流れの前の画面に戻れる」ことと、戻るまでに押す回数は、
// ここで確かめる。押すのはブラウザのボタンではなく `history.back()` だが、戻る履歴は
// 同じものである。
//
// 予約の流れの中で作った履歴の項目（日時選択・内容の確認など）は、完了のあとも残り、
// アプリからは消せない。開けない項目に戻るたびに、その項目をメニュー選択に置き換える
// ので、項目の数だけメニュー選択が続いてから、前の画面に戻る。
//
// 予約の完了のあとの 3 つの道と、ログアウトのあとを、1 つのテストにまとめている。
// アプリを出し直すと、ブラウザの履歴と前の画面が残って安定しないため、1 回だけ出し、
// お客さんは画面のログアウトで替える（予約は同時に 3 件までなので、道ごとに別の
// お客さんにする）。
//
// 前提と実行の方法は、reservation_test.dart と同じ（docs/development/development.md）。
import 'dart:js_interop';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/app_container.dart';
import 'package:reservation_app/core/environment/firebase_emulator_settings.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';
import 'package:reservation_app/features/auth/presentation/welcome_page.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/home/presentation/shop_page.dart';
import 'package:reservation_app/features/reservation/application/slot_availability_providers.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/booking_week.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/my_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_complete_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/reservation/presentation/slot_conflict_dialog.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';

import 'support.dart';

/// 予約するメニュー（初期データの「全身整体」60 分。tool/firebase/src/seed_data.ts）。
const _menuId = 'zenshin-60';

/// ブラウザの「戻る」（本物の履歴を 1 つ戻す）。
@JS('history.back')
external void _historyBack();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  late String store;

  setUpAll(() async {
    container = createAppContainer();
    // 本物の Firebase には接続しない（reservation_test.dart と同じ）。
    expect(
      container.read(firebaseEmulatorSettingsProvider),
      isNotNull,
      reason: '--dart-define-from-file=config/dev.json を付けて実行してください',
    );
    await startFirebase(container);
    store = container.read(storeIdProvider);
  });

  tearDownAll(() => container.dispose());

  testWidgets('ブラウザの「戻る」を押し続けると、開けない画面は出ずに、前の画面に戻れる'
      '（#247・#255）', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const App()),
    );
    String location() => container.read(appRouterProvider).state.uri.path;

    /// ようこそから、新しい匿名のお客さんでログインして、ホームを開く。
    Future<void> logIn() async {
      await tapWhenFound(tester, find.byKey(WelcomeKeys.login));
      await tapWhenFound(tester, find.byKey(LoginPage.tryAsCustomerKey));
      await pumpUntilFound(tester, find.byKey(HomeKeys.customerName));
      expect(location(), AppRoutes.home);
    }

    /// マイページの「ログアウト」で、ようこそに戻る。
    Future<void> logOut() async {
      await tapWhenFound(tester, find.byKey(AppTabKeys.customerMypage));
      await tapWhenFound(tester, find.byKey(MyPageKeys.logout));
      await tapWhenFound(tester, find.byKey(LogoutDialog.confirmKey));
      await pumpUntilFound(tester, find.byKey(WelcomeKeys.login));
    }

    /// 下のタブの「予約する」から、メニューを選んで日時選択に進む。
    Future<void> openDatetimeFromTab() async {
      await tapWhenFound(tester, find.byKey(AppTabKeys.customerReserve));
      await tapWhenFound(tester, find.byKey(MenuSelectionKeys.card(_menuId)));
      await tapWhenFound(tester, find.byKey(MenuSelectionKeys.next));
    }

    /// 日時選択で、最初の週の 2 日目以降の最初の ◎ を選び、内容の確認に進む。
    Future<void> chooseDateTime() async {
      expect(location(), AppRoutes.reserveDatetime);
      await pumpUntilFound(tester, find.byKey(WeekTableKeys.body));
      final week = BookingWeek.first(
        container.read(bookingPeriodProvider).requireValue,
      );
      final (date, time) = firstFreeCell(week.dates.skip(1));
      await tapWhenFound(tester, find.byKey(WeekTableKeys.cell(date, time)));
      await tapWhenFound(tester, find.byKey(DatetimeSelectionKeys.next));
      expect(location(), AppRoutes.reserveConfirm);
    }

    /// 「予約を確定する」を押して、完了が出るまで待つ。
    Future<void> confirm() async {
      await tapWhenFound(
        tester,
        find.byKey(ReservationConfirmKeys.confirmButton),
      );
      await pumpUntilFound(
        tester,
        find.byKey(ReservationCompleteKeys.backToHome),
      );
      expect(location(), AppRoutes.reserveComplete);
    }

    /// 内容の確認で選んでいる時間に、先に予約を入れる（枠の競合にする）。
    Future<void> bookSelectedSlotFirst() async {
      final draft = container.read(reservationFlowProvider);
      final customer = container.read(authRepositoryProvider).currentUser!;
      final staffMember = await container
          .read(availabilityRepositoryProvider)
          .watchAssignedStaffMember(storeId: store)
          .firstWhere((staff) => staff != null)
          .timeout(e2eTimeout);
      final repository = container.read(reservationRepositoryProvider);
      await repository
          .createReservation(
            storeId: store,
            reservationId: repository.newReservationId(storeId: store),
            reservation: NewReservation(
              customerUid: customer.uid,
              customerName: customer.displayName ?? '',
              staffMemberId: staffMember!.id,
              menu: draft.menu!,
              startAt: draft.startAt!,
            ),
          )
          .timeout(e2eTimeout);
    }

    /// ブラウザの「戻る」を、ホームに戻るまで 1 回ずつ押し、押すたびに出た画面の
    /// URL を返す。
    Future<List<String>> backUntilHome() async {
      final shown = <String>[];
      while (shown.lastOrNull != AppRoutes.home && shown.length < 10) {
        _historyBack();
        // 履歴から戻すのと、画面の切り替えの動きを待つ。
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        shown.add(location());
        // 内容の確認・日時選択・完了は、どれも出ない。
        expect(find.byKey(ReservationConfirmKeys.confirmButton), findsNothing);
        expect(find.byKey(DatetimeSelectionKeys.next), findsNothing);
        expect(find.byKey(ReservationCompleteKeys.backToHome), findsNothing);
      }
      return shown;
    }

    // 1. ホームのメニューのカードから入ったとき。
    //    残る項目は、日時選択・内容の確認の 2 つ。
    await logIn();
    await tapWhenFound(tester, find.byKey(HomeKeys.menuCard(_menuId)));
    await chooseDateTime();
    await confirm();
    expect(
      await backUntilHome(),
      [AppRoutes.reserve, AppRoutes.reserve, AppRoutes.home],
      reason: 'ホームのメニューのカードから入ったとき',
    );
    expect(find.byKey(HomeKeys.customerName), findsOneWidget);

    // 2. 下のタブの「予約する」から入ったとき。
    //    残る項目は、メニュー選択・日時選択・内容の確認の 3 つ。
    await logOut();
    await logIn();
    await openDatetimeFromTab();
    await chooseDateTime();
    await confirm();
    expect(
      await backUntilHome(),
      [
        AppRoutes.reserve,
        AppRoutes.reserve,
        AppRoutes.reserve,
        AppRoutes.home,
      ],
      reason: '下のタブの「予約する」から入ったとき',
    );

    // 3. 下のタブの「予約する」から入り、枠の競合で日時を選び直したとき。
    //    残る項目は、2. の 3 つと、競合で戻った日時選択・もう一度の内容の確認の 5 つ。
    await logOut();
    await logIn();
    await openDatetimeFromTab();
    await chooseDateTime();
    await bookSelectedSlotFirst();
    await tapWhenFound(
      tester,
      find.byKey(ReservationConfirmKeys.confirmButton),
    );
    await tapWhenFound(tester, find.byKey(SlotConflictDialog.confirmKey));
    await chooseDateTime();
    await confirm();
    expect(
      await backUntilHome(),
      [
        AppRoutes.reserve,
        AppRoutes.reserve,
        AppRoutes.reserve,
        AppRoutes.reserve,
        AppRoutes.reserve,
        AppRoutes.home,
      ],
      reason: '枠の競合で日時を選び直したとき',
    );

    // 4. ログアウトしたあと（#255）。ログインの前に、ログインしていない人のお店を
    //    開いておき、ログアウトのあとに「戻る」を押し続けると、お客さんの画面は
    //    出ずに、お店まで戻れることを確かめる（アプリより前のページまで戻ると、
    //    テストのページから出てしまうため、お店を目印にする）。
    //    残る項目は、お店のあとの、ホーム（ログインで置き換わったもの）の 1 つ。
    await logOut();
    await tapWhenFound(tester, find.byKey(WelcomeKeys.shop));
    expect(location(), AppRoutes.welcomeShop);
    await tapWhenFound(tester, find.byKey(ShopKeys.reserve));
    await tapWhenFound(tester, find.byKey(LoginPage.tryAsCustomerKey));
    await pumpUntilFound(tester, find.byKey(HomeKeys.customerName));
    await logOut();
    final shown = <String>[];
    while (shown.lastOrNull != AppRoutes.welcomeShop && shown.length < 10) {
      _historyBack();
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      shown.add(location());
      expect(find.byKey(HomeKeys.customerName), findsNothing);
      expect(find.byKey(LoginPage.tryAsCustomerKey), findsNothing);
    }
    expect(
      shown,
      [AppRoutes.welcome, AppRoutes.welcomeShop],
      reason: 'ログアウトしたあと',
    );
  });
}
