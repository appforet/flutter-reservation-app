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
import 'package:flutter/material.dart';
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
import 'package:reservation_app/features/auth/domain/auth_repository.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_repository.dart';
import 'package:reservation_app/features/reservation/data/firestore_reservation_repository.dart';
import 'package:reservation_app/features/reservation/domain/availability_repository.dart';
import 'package:reservation_app/features/reservation/domain/new_reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/reservation/domain/reservation_repository.dart';
import 'package:reservation_app/features/reservation/presentation/customer_reservations_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_complete_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_page.dart';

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

    // お客さんとして試す（匿名ログイン）と、ホームが開く。
    await _tap(tester, find.byKey(LoginPage.tryAsCustomerKey));
    await _pumpUntilFound(tester, find.byKey(HomeKeys.reserveButton));
    expect(location(), AppRoutes.home);

    // 浮いた「予約する」→ メニュー選択 → 日時選択の週の表。
    await _tap(tester, find.byKey(HomeKeys.reserveButton));
    await _tap(tester, find.byKey(MenuSelectionKeys.card(_menuId)));
    expect(location(), AppRoutes.reserveDatetime);

    // 表の ○ のうち、最初のものを押す。サンプル予約の時間は × になっている。
    final freeCell = find.ancestor(
      of: find.text('○'),
      matching: find.byWidgetPredicate((widget) => _slotCellOf(widget) != null),
    );
    await _pumpUntilFound(tester, freeCell);
    final (date, time) = _slotCellOf(tester.widget(freeCell.first))!;
    await _tap(tester, freeCell.first);

    // 内容の確認 → 確定 → 完了画面の「予約一覧を見る」。
    expect(location(), AppRoutes.reserveConfirm);
    await _tap(tester, find.byKey(ReservationConfirmKeys.confirmButton));
    await _tap(tester, find.byKey(ReservationCompleteKeys.viewReservations));
    expect(location(), AppRoutes.reservations);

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

    // その予約が、予約一覧に「予約済み」で表示される。
    final row = find.byKey(CustomerReservationsKeys.row(reservation.id));
    await _pumpUntilFound(tester, row);
    expect(_textIn(row, '全身整体'), findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.textContaining(formatTime(time))),
      findsOneWidget,
    );
    expect(
      _textIn(
        find.byKey(CustomerReservationsKeys.status(reservation.id)),
        '予約済み',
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
    final sampleSlots = await FirebaseFirestore.instance
        .collection('stores/$store/staffMembers/$staffMemberId/slots')
        .where('reservationId', isEqualTo: _sampleReservationId)
        .get()
        .timeout(_timeout);
    expect(sampleSlots.docs, isNotEmpty, reason: '初期データ（make seed）を入れてください');
    final sampleStart = sampleSlots.docs
        .map((doc) => (doc.data()['startAt']! as Timestamp).toDate().toUtc())
        .reduce((a, b) => a.isBefore(b) ? a : b);

    NewReservation reservationAt(DateTime startAt) => NewReservation(
      customerUid: customer.uid,
      customerName: customerNameOf(customer.displayName),
      staffMemberId: staffMemberId,
      menu: menu!,
      startAt: startAt,
    );

    // 同じ内容で時間だけを空いている時間に変えると、作れる（ルールにも通る内容であることの確認）。
    // 予約できる期間（30 日先まで）の外は、画面からは予約されないので、空いている。
    final freeStart = await _freeStartAfter(
      sampleStart.add(const Duration(days: 60)),
      store: store,
      staffMemberId: staffMemberId,
      menu: menu!,
    );
    await repository
        .createReservation(
          storeId: store,
          reservationId: repository.newReservationId(storeId: store),
          reservation: reservationAt(freeStart),
        )
        .timeout(_timeout);

    // サンプル予約と同じ時間に、本物のリポジトリの実装から直接作ろうとすると、枠の競合になる。
    final rejectedId = repository.newReservationId(storeId: store);
    await expectLater(
      repository.createReservation(
        storeId: store,
        reservationId: rejectedId,
        reservation: reservationAt(sampleStart),
      ),
      throwsA(isA<WriteConflictException>()),
    );

    // 拒否された予約は、作られていない。
    final mine = await repository
        .watchCustomerReservations(storeId: store, customerUid: customer.uid)
        .first
        .timeout(_timeout);
    expect(mine.map((r) => r.id), isNot(contains(rejectedId)));
  });
}

/// 週の表のます目の Key（`slotCell:2026-11-13T10:00`）から、日付と時刻を読む。
/// ます目でなければ `null`。
(JstDate, JstTime)? _slotCellOf(Widget widget) {
  if (widget.key case ValueKey<String>(
    :final value,
  ) when value.startsWith('slotCell:')) {
    final [date, time] = value.substring('slotCell:'.length).split('T');
    return (JstDate.parse(date), JstTime.parse(time));
  }
  return null;
}

/// [menu] の所要時間ぶんの占有の記録が 1 件もない開始時刻を、[from] から 1 日ずつ探す。
/// 何度実行しても（初期データを入れ直さなくても）空いている時間を使えるようにする。
Future<DateTime> _freeStartAfter(
  DateTime from, {
  required String store,
  required String staffMemberId,
  required Menu menu,
}) async {
  final slots = FirebaseFirestore.instance.collection(
    'stores/$store/staffMembers/$staffMemberId/slots',
  );
  for (var day = 0; day < 30; day++) {
    final start = from.add(Duration(days: day));
    final snapshots = await Future.wait([
      for (final slotStart in NewReservation(
        customerUid: '',
        customerName: '',
        staffMemberId: staffMemberId,
        menu: menu,
        startAt: start,
      ).slotStarts)
        slots.doc(slotIdOf(slotStart)).get(),
    ]).timeout(_timeout);
    if (snapshots.every((snapshot) => !snapshot.exists)) return start;
  }
  throw StateError('空いている時間が見つかりません（make seed で初期データを入れ直してください）');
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
