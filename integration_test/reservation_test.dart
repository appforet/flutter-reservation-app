// 統合テスト（Testing Strategy 7〜9・11、L13）: Web（Chrome）でアプリを起動し、
// Firebase のエミュレータ（Auth と Firestore）に、偽物ではない本物のリポジトリの実装
// （lib/app_container.dart のつなぎ方。main.dart と同じ）で接続して確かめる。
//
// ロボットテストは偽物のリポジトリを使い、ルールのテストは Node.js から直接 Firestore を
// 呼ぶので、Firestore とやり取りする Dart のコード（トランザクション、データと型の変換）は
// ここでだけ通る。
//
// 前提: エミュレータを起動し、`make seed` で初期データ（サンプル予約を含む）を入れておく。
// 実行は ChromeDriver を起動したうえで、次のコマンドで行う（手順は README）。
//
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/reservation_test.dart \
//     -d web-server --dart-define-from-file=config/dev.json
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/app_container.dart';
import 'package:reservation_app/core/environment/firebase_emulator_settings.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/time/jst_format.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/welcome_page.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/profile/data/profile_repository.dart';
import 'package:reservation_app/features/reservation/application/slot_availability_providers.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/reservation/data/reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/booking_week.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/slot_minutes.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/my_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_complete_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_detail_page.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';

/// 予約するメニュー（初期データの「全身整体」60 分。tool/firebase/src/seed_data.ts）。
const _menuId = 'zenshin-60';

/// 初期データの 1 件目のサンプル予約の ID（翌日以降の最初の営業日の 10:00。seed_data.ts）。
const _sampleReservationId = 'sample-1';

/// エミュレータとのやり取りを待つ上限。
const _timeout = Duration(seconds: 30);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  late String store;

  setUpAll(() async {
    container = createAppContainer();
    // 本物の Firebase には接続しない（Testing Strategy 8）。
    // `--dart-define-from-file=config/dev.json` を付けずに実行したら、接続する前に止める。
    expect(
      container.read(firebaseEmulatorSettingsProvider),
      isNotNull,
      reason: '--dart-define-from-file=config/dev.json を付けて実行してください',
    );
    await startFirebase(container);
    store = container.read(storeIdProvider);
  });

  tearDownAll(() => container.dispose());

  testWidgets('匿名ログインしたお客さんが予約すると、その予約が予約一覧に表示される', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const App()),
    );
    String location() => container.read(appRouterProvider).state.uri.path;

    // 最初の画面のようこそから「ログイン」でログイン画面に進み、お客さんとして試す
    // （匿名ログイン）と、ホームが開く。
    await _tap(tester, find.byKey(WelcomeKeys.login));
    await _tap(tester, find.byKey(LoginPage.tryAsCustomerKey));
    await _pumpUntilFound(tester, find.byKey(HomeKeys.customerName));
    expect(location(), AppRoutes.home);

    // 下のタブの「予約する」→ メニュー選択（カード →「日時を選ぶ」）→ 日時選択の週の表。
    await _tap(tester, find.byKey(AppTabKeys.customerReserve));
    await _tap(tester, find.byKey(MenuSelectionKeys.card(_menuId)));
    await _tap(tester, find.byKey(MenuSelectionKeys.next));
    expect(location(), AppRoutes.reserveDatetime);

    // 最初の週の表の ◎ のうち、最初のものを選んで「確認画面へ」。サンプル予約の時間は × になっている。
    // 最初の週の初日は飛ばす（当日予約を受け付けない設定なら明日、受け付ける設定なら今日）。
    // 明日なら、表を出してから確定するまでに日本時間の 0 時を過ぎると当日になり、今日なら
    // 当日予約の締切を過ぎることがあり、どちらも確定で期間の外として断られるため。
    await _pumpUntilFound(tester, find.byKey(WeekTableKeys.body));
    final week = BookingWeek.first(
      container.read(bookingPeriodProvider).requireValue,
    );
    final (date, time) = _firstFreeCell(week.dates.skip(1));
    await _tap(tester, find.byKey(WeekTableKeys.cell(date, time)));
    await _tap(tester, find.byKey(DatetimeSelectionKeys.next));

    // 内容の確認 → 確定 → 完了画面の「ホームに戻る」→ 下のタブの「マイページ」。
    expect(location(), AppRoutes.reserveConfirm);
    await _tap(tester, find.byKey(ReservationConfirmKeys.confirmButton));
    await _tap(tester, find.byKey(ReservationCompleteKeys.backToHome));
    expect(location(), AppRoutes.home);
    await _tap(tester, find.byKey(AppTabKeys.customerMypage));
    expect(location(), AppRoutes.mypage);

    // 作った予約を、本物のリポジトリでエミュレータから読む。新しい匿名のお客さんなので 1 件だけ。
    final customerUid = container.read(authRepositoryProvider).currentUser!.uid;
    final reservations = await container
        .read(reservationRepositoryProvider)
        .watchCustomerReservations(storeId: store, customerUid: customerUid)
        .firstWhere((list) => list.isNotEmpty)
        .timeout(_timeout);
    final reservation = reservations.single;
    expect(JstDate.fromInstant(reservation.startAt), date);
    expect(JstTime.fromInstant(reservation.startAt), time);
    expect(reservation.menuName, '全身整体');
    expect(reservation.status, ReservationStatus.booked);

    // ログインのあとに、本物のリポジトリのトランザクションでプロフィールができ（ルールが
    // 許した）、予約にはプロフィールのお名前が残る（#134 要件 4・10・27）。
    final profile = await container
        .read(profileRepositoryProvider)
        .watchProfile(storeId: store, uid: customerUid)
        .first
        .timeout(_timeout);
    expect(profile.fields.lastName, 'ゲスト');
    expect(profile.fields.firstName, matches(RegExp(r'^[A-Z0-9]{4}$')));
    expect(profile.memberNumber, greaterThan(0));
    final reservationDoc = await FirebaseFirestore.instance
        .doc('stores/$store/reservations/${reservation.id}')
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout);
    expect(reservationDoc.data()?['customerName'], profile.fullName);
    // すでにあるので、2 回目は何も書かずに成功する（#134 要件 8）。
    expect(
      await container
          .read(profileRepositoryProvider)
          .createProfileIfAbsent(
            storeId: store,
            uid: customerUid,
            fields: profile.fields,
          )
          .timeout(_timeout),
      isFalse,
    );

    // その予約が、マイページの「ご予約中」に出て、予約詳細では「予約確定」と出る。
    final row = find.byKey(MyPageKeys.row(reservation.id));
    await _pumpUntilFound(tester, row);
    expect(
      find.descendant(of: row, matching: find.textContaining('全身整体')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.textContaining(formatTime(time))),
      findsOneWidget,
    );
    await _tap(tester, row);
    expect(location(), AppRoutes.reservationDetail(reservation.id));
    expect(
      _textIn(
        find.byKey(ReservationDetailKeys.status(reservation.id)),
        '予約確定',
      ),
      findsOneWidget,
    );
  });

  testWidgets('サンプル予約と同じ時間に予約を作ろうとすると、枠の競合のエラーになる', (tester) async {
    final auth = container.read(authRepositoryProvider);
    if (auth.currentUser == null) {
      await auth.signInAnonymously(displayName: 'ゲスト-TEST');
    }
    final customer = auth.currentUser!;
    final repository = container.read(reservationRepositoryProvider);

    final staffMember = await container
        .read(availabilityRepositoryProvider)
        .watchAssignedStaffMember(storeId: store)
        .firstWhere((staff) => staff != null)
        .timeout(_timeout);
    final staffMemberId = staffMember!.id;
    final menu = await container
        .read(menuRepositoryProvider)
        .fetchMenu(storeId: store, menuId: _menuId)
        .timeout(_timeout);
    expect(menu, isNotNull, reason: '初期データ（make seed）を入れてください');

    // サンプル予約の時間を、エミュレータの占有の記録から特定する
    // （スクリプトが「翌日以降の数日」に入れるので、日時はテストの側では決めない）。
    final slots = FirebaseFirestore.instance.collection(
      'stores/$store/staffMembers/$staffMemberId/slots',
    );
    Future<Map<String, Map<String, Object?>>> slotsOf(String reservationId) =>
        slots
            .where('reservationId', isEqualTo: reservationId)
            .get(const GetOptions(source: Source.server))
            .timeout(_timeout)
            .then(
              (snapshot) => {
                for (final doc in snapshot.docs) doc.id: doc.data(),
              },
            );
    final sampleSlots = await slotsOf(_sampleReservationId);
    expect(sampleSlots, isNotEmpty, reason: '初期データ（make seed）を入れてください');
    final sampleStart = sampleSlots.values
        .map((data) => (data['startAt']! as Timestamp).toDate().toUtc())
        .reduce((a, b) => a.isBefore(b) ? a : b);

    // サンプル予約と同じ時間に、本物のリポジトリの実装から直接作ろうとすると、枠の競合になる。
    // リポジトリは、ルールの拒否（permission-denied）も枠の競合にする。占有の記録の判定が
    // 壊れて書き込みに進んでも、ルールが拒否して同じ例外になるので、元の例外で区別し、
    // Dart のトランザクションが占有の記録を見つけて断ったことを確かめる。
    final rejectedId = repository.newReservationId(storeId: store);
    await expectLater(
      repository.createReservation(
        storeId: store,
        reservationId: rejectedId,
        reservation: NewReservation(
          customerUid: customer.uid,
          customerName: customer.displayName ?? '',
          staffMemberId: staffMemberId,
          menu: menu!,
          startAt: sampleStart,
        ),
      ),
      throwsA(
        isA<WriteConflictException>().having(
          (e) => e.cause,
          'cause',
          isNot(
            isA<FirebaseException>().having(
              (e) => e.code,
              'code',
              'permission-denied',
            ),
          ),
        ),
      ),
    );

    // 拒否のあとも、サンプル予約の占有の記録はそのままで、拒否した予約を指す記録もない。
    expect(await slotsOf(_sampleReservationId), sampleSlots);
    expect(await slotsOf(rejectedId), isEmpty);

    // 拒否された予約は、作られていない。
    final mine = await repository
        .watchCustomerReservations(storeId: store, customerUid: customer.uid)
        .first
        .timeout(_timeout);
    expect(mine.map((r) => r.id), isNot(contains(rejectedId)));
  });
}

/// [dates] の日の、週の表の ◎ のます目のうち、最初のもの（日付の早い順、時刻の早い順）。
///
/// ます目は `WeekTableKeys.cell` で探す（Key の文字列の形には頼らない）。
(JstDate, JstTime) _firstFreeCell(Iterable<JstDate> dates) {
  for (final date in dates) {
    for (var minutes = 0; minutes < 24 * 60; minutes += slotMinutes) {
      final time = JstTime.fromMinutes(minutes);
      final mark = find.descendant(
        of: find.byKey(WeekTableKeys.cell(date, time)),
        matching: find.text('◎'),
      );
      if (mark.evaluate().isNotEmpty) return (date, time);
    }
  }
  fail('週の表に、予約できる時間（◎）がありません: $dates');
}

Finder _textIn(Finder parent, String text) =>
    find.descendant(of: parent, matching: find.text(text));

/// [finder] が見つかるまで、画面を更新しながら待つ。
///
/// エミュレータとの通信中は進行表示が回り続けるので、`pumpAndSettle` では待てない。
Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  final deadline = DateTime.now().add(_timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(deadline)) {
      fail('$_timeout 待っても見つかりませんでした: $finder');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// [finder] が見つかるまで待ってから押し、画面の切り替えの動きが終わるまで進める。
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _pumpUntilFound(tester, finder);
  await tester.ensureVisible(finder.first);
  await tester.tap(finder.first);
  await tester.pump();
  // 画面の切り替えの動き（300ms ほど）を進める。
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
