import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/presentation/menu_edit_page.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/session_expired.dart';

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

/// スタッフでログインして、[location]（メニューの追加・編集）を開く。
Future<AppHarness> _open(
  WidgetTester tester,
  String location, {
  FakeMenuRepository? menus,
  bool settle = true,
}) async {
  final app = await AppHarness.pump(
    tester,
    auth: FakeAuthRepository(signedInUser: _staff),
    menus: menus,
    // 入力欄・画像の枠・保存のボタンが 1 画面に収まる高さにする。
    size: const Size(390, 1000),
  );
  app.router.go(location);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
  return app;
}

Future<AppHarness> _openNew(WidgetTester tester, {FakeMenuRepository? menus}) =>
    _open(tester, AppRoutes.staffMenuNew, menus: menus);

Future<AppHarness> _openEdit(
  WidgetTester tester,
  String menuId, {
  FakeMenuRepository? menus,
}) => _open(tester, AppRoutes.staffMenuEdit(menuId), menus: menus);

/// 新しいメニューの必須の項目（名前・所要時間・料金）を入れる。
Future<void> _fillRequired(
  AppHarness app, {
  String name = '腰の集中ケア',
  int minutes = 60,
  String price = '5000',
}) async {
  await app.enterText(MenuEditKeys.name, name);
  await app.tap(MenuEditKeys.duration(minutes));
  await app.enterText(MenuEditKeys.price, price);
}

bool _buttonEnabled(WidgetTester tester, Key key) =>
    tester
        .widget<ButtonStyleButton>(
          find.descendant(
            of: find.byKey(key),
            matching: find.bySubtype<ButtonStyleButton>(),
            matchRoot: true,
          ),
        )
        .onPressed !=
    null;

bool _saveEnabled(WidgetTester tester) =>
    _buttonEnabled(tester, MenuEditKeys.save);

/// [key] の入力欄（`TextFormField`）の中の `TextField`。
TextField _field(WidgetTester tester, Key key) => tester.widget<TextField>(
  find.descendant(of: find.byKey(key), matching: find.byType(TextField)),
);

bool _fieldEnabled(WidgetTester tester, Key key) =>
    _field(tester, key).enabled ?? true;

String _fieldText(WidgetTester tester, Key key) =>
    _field(tester, key).controller!.text;

Finder _textIn(Key key, String text) => find.descendant(
  of: find.byKey(key),
  matching: find.text(text),
  matchRoot: true,
);

/// 選ばれている（読み上げで「選択中」）所要時間。
Set<int> _selectedDurations(WidgetTester tester) => {
  for (final minutes in [30, 60, 90, 120])
    if (tester
            .widget<Semantics>(
              find
                  .descendant(
                    of: find.byKey(MenuEditKeys.duration(minutes)),
                    matching: find.byType(Semantics),
                  )
                  .first,
            )
            .properties
            .selected ??
        false)
      minutes,
};

/// 上部のバーの題名。
Finder _title(String text) =>
    find.descendant(of: find.byType(AppTopBar), matching: find.text(text));

void main() {
  group('メニューの追加', () {
    testWidgets('キーボードが出ている間も、スクロールして「保存する」をキーボードの上に出して押せる', (
      tester,
    ) async {
      final menus = FakeMenuRepository();
      await _openEdit(tester, 'zenshin-60', menus: menus);

      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(MenuEditKeys.save),
        100,
        // 本文のリストの Scrollable（入力欄の中の Scrollable より外側にある）。
        scrollable: find
            .descendant(
              of: find.byType(MenuEditPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();

      final save = tester.getRect(find.byKey(MenuEditKeys.save));
      expect(save.bottom, lessThanOrEqualTo(1000 - 600));
      await tester.tap(find.byKey(MenuEditKeys.save));
      await tester.pumpAndSettle();
      expect(menus.writes, ['updateMenu:zenshin-60']);
    });

    testWidgets('見出し「メニュー登録」と「管理者」、画像の枠・空の入力欄・所要時間・料金・「保存する」が出る', (
      tester,
    ) async {
      await _openNew(tester);

      expect(_title('メニュー登録'), findsOneWidget);
      expect(_title('管理者'), findsOneWidget);
      expect(_fieldText(tester, MenuEditKeys.name), isEmpty);
      expect(find.text('メニュー名'), findsOneWidget);
      expect(find.text('0/30'), findsOneWidget);
      expect(_textIn(MenuEditKeys.imageUpload, 'メニュー画像を追加'), findsOneWidget);
      expect(
        _textIn(MenuEditKeys.imageUpload, '推奨サイズ 1200×800px'),
        findsOneWidget,
      );
      expect(find.text('所要時間'), findsOneWidget);
      expect(find.text('料金（税込）'), findsOneWidget);
      expect(find.text('円'), findsOneWidget);
      // メニュー名と料金は必須。
      expect(find.text('必須'), findsNWidgets(2));
      expect(_selectedDurations(tester), isEmpty);
      expect(_textIn(MenuEditKeys.save, '保存する'), findsOneWidget);
      // 入力するまでは保存できない。
      expect(_saveEnabled(tester), isFalse);
      // まだ保存していないので、削除はない。
      expect(find.byKey(MenuEditKeys.delete), findsNothing);
    });

    testWidgets('「メニュー画像を追加」を押すと「準備中です」と出し、何も保存しない', (tester) async {
      final menus = FakeMenuRepository();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await app.tap(MenuEditKeys.imageUpload);

      expect(find.text('準備中です'), findsOneWidget);
      expect(menus.writes, isEmpty);
      expect(menus.all.value, seedMenus);
      expect(app.location, AppRoutes.staffMenuEdit('zenshin-60'));
      // 同梱の画像の一覧はない。
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('説明文・初回限定・公開の切り替えは出さない', (tester) async {
      await _openNew(tester);

      for (final text in [
        '説明文',
        '初回限定メニューにする',
        'アプリに公開する',
        '公開中',
      ]) {
        expect(find.text(text), findsNothing, reason: text);
      }
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('所要時間は「30分」「60分」「90分」「120分」からしか選べない', (tester) async {
      await _openNew(tester);

      for (final minutes in [30, 60, 90, 120]) {
        expect(
          _textIn(MenuEditKeys.duration(minutes), '$minutes分'),
          findsOneWidget,
          reason: '$minutes',
        );
      }
      expect(find.text('45分'), findsNothing);

      await tester.tap(find.byKey(MenuEditKeys.duration(90)));
      await tester.pumpAndSettle();
      expect(_selectedDurations(tester), {90});
      // 選んでいるものをもう一度押しても、選んでいない状態には戻らない。
      await tester.tap(find.byKey(MenuEditKeys.duration(90)));
      await tester.pumpAndSettle();
      expect(_selectedDurations(tester), {90});
    });

    testWidgets('名前・所要時間・料金がそろうと、保存できる。名前の文字数を「4/30」の形で出す', (
      tester,
    ) async {
      final app = await _openNew(tester);

      await app.enterText(MenuEditKeys.name, '全身整体');
      await tester.pump();
      expect(find.text('4/30'), findsOneWidget);
      expect(_saveEnabled(tester), isFalse);

      await app.tap(MenuEditKeys.duration(60));
      expect(_saveEnabled(tester), isFalse);

      await app.enterText(MenuEditKeys.price, '0');
      expect(_saveEnabled(tester), isTrue);
    });

    testWidgets('名前が 31 文字・料金が負の数や小数のときは、保存できず、その入力欄をエラーの色にする', (
      tester,
    ) async {
      final app = await _openNew(tester);
      await _fillRequired(app);
      expect(_saveEnabled(tester), isTrue);

      await app.enterText(MenuEditKeys.name, 'あ' * 31);
      expect(find.text('31/30'), findsOneWidget);
      expect(
        _field(tester, MenuEditKeys.name).decoration!.errorText,
        '31/30',
      );
      expect(_saveEnabled(tester), isFalse);

      await app.enterText(MenuEditKeys.name, 'あ' * 30);
      expect(_saveEnabled(tester), isTrue);

      for (final price in ['-1', '1.5']) {
        await app.enterText(MenuEditKeys.price, price);
        expect(_saveEnabled(tester), isFalse, reason: price);
        expect(
          _field(tester, MenuEditKeys.price).decoration!.errorText,
          isNotNull,
          reason: price,
        );
      }
    });

    testWidgets('保存すると、メニューが一覧の最後に加わる', (
      tester,
    ) async {
      final menus = FakeMenuRepository();
      final app = await _openNew(tester, menus: menus);
      await _fillRequired(app, name: '  腰の集中ケア　', minutes: 120);

      await app.tap(MenuEditKeys.save);

      expect(menus.writes, ['addMenu:new-1']);
      final added = menus.all.value.last;
      expect(menus.all.value, hasLength(seedMenus.length + 1));
      expect(
        added,
        Menu(
          id: added.id,
          // 前後の空白は除いて保存する。
          name: '腰の集中ケア',
          durationMinutes: 120,
          priceYen: 5000,
          isPublished: true,
        ),
      );
    });

    testWidgets('保存すると、元の画面のまま画面下部に「保存しました」が出て、入力は残る。続けて保存しても同じメニューを書き換える', (
      tester,
    ) async {
      final menus = FakeMenuRepository();
      final app = await _openNew(tester, menus: menus);
      await _fillRequired(app);

      await app.tap(MenuEditKeys.save);

      expect(app.location, AppRoutes.staffMenuNew);
      expect(_textIn(WriteFeedbackKeys.succeeded, '保存しました'), findsOneWidget);
      expect(
        tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
        AppColors.ink,
      );
      expect(_fieldText(tester, MenuEditKeys.name), '腰の集中ケア');

      final addedId = menus.all.value.last.id;
      await app.enterText(MenuEditKeys.price, '5500');
      await app.tap(MenuEditKeys.save);

      expect(menus.writes, ['addMenu:$addedId', 'updateMenu:$addedId']);
      expect(menus.all.value, hasLength(seedMenus.length + 1));
      expect(menus.all.value.last.priceYen, 5500);
    });
  });

  group('メニューの編集', () {
    testWidgets('見出し「メニュー登録」と、保存済みの内容が入った入力欄と「このメニューを削除」が出る', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _openEdit(tester, 'zenshin-60');

      expect(_title('メニュー登録'), findsOneWidget);
      expect(_textIn(MenuEditKeys.delete, 'このメニューを削除'), findsOneWidget);
      expect(_fieldText(tester, MenuEditKeys.name), '全身整体');
      expect(find.text('4/30'), findsOneWidget);
      expect(_selectedDurations(tester), {60});
      expect(_fieldText(tester, MenuEditKeys.price), '6000');
      expect(_saveEnabled(tester), isTrue);
      semantics.dispose();
    });

    testWidgets('名前・所要時間・料金を変えて保存できる。追加した順は変わらない', (tester) async {
      final menus = FakeMenuRepository();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await app.enterText(MenuEditKeys.name, '全身整体（しっかり）');
      await app.tap(MenuEditKeys.duration(90));
      await app.enterText(MenuEditKeys.price, '9000');
      await app.tap(MenuEditKeys.save);

      expect(menus.writes, ['updateMenu:zenshin-60']);
      expect(
        menus.all.value.first,
        const Menu(
          id: 'zenshin-60',
          name: '全身整体（しっかり）',
          durationMinutes: 90,
          priceYen: 9000,
          isPublished: true,
        ),
      );
      expect(app.location, AppRoutes.staffMenuEdit('zenshin-60'));
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('非公開のメニューを保存しても、非公開のまま（公開の切り替えは出さない）', (tester) async {
      final menus = FakeMenuRepository(
        menus: [
          ...seedMenus.take(2),
          seedMenus.last.copyWith(isPublished: false),
        ],
      );
      final app = await _openEdit(tester, 'kata-kubi-30', menus: menus);

      await app.enterText(MenuEditKeys.price, '4000');
      await app.tap(MenuEditKeys.save);

      expect(menus.writes, ['updateMenu:kata-kubi-30']);
      expect(menus.all.value.last.priceYen, 4000);
      expect(menus.all.value.last.isPublished, isFalse);
    });

    testWidgets('所要時間が選択肢にない値で保存されていたら、選び直すまで保存できない', (tester) async {
      final menus = FakeMenuRepository(
        menus: [seedMenus.first.copyWith(durationMinutes: 45)],
      );
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      expect(_selectedDurations(tester), isEmpty);
      expect(_saveEnabled(tester), isFalse);
      await app.tap(MenuEditKeys.duration(30));
      expect(_saveEnabled(tester), isTrue);
    });

    testWidgets('読み込み中は進行表示を出し、「保存する」は出さない', (tester) async {
      final menus = FakeMenuRepository()..all.hold = true;
      await _open(
        tester,
        AppRoutes.staffMenuEdit('zenshin-60'),
        menus: menus,
        settle: false,
      );

      expect(find.byKey(AsyncSectionKeys.loading), findsOneWidget);
      expect(find.byKey(MenuEditKeys.save), findsNothing);
    });

    testWidgets('読み込みに失敗したら「読み込めませんでした」と「再試行」を出し、再試行で読み直す', (
      tester,
    ) async {
      final menus = FakeMenuRepository()..all.error = StateError('読めない');
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      expect(_textIn(AsyncSectionKeys.failed, '読み込めませんでした'), findsOneWidget);
      expect(find.byKey(MenuEditKeys.save), findsNothing);

      menus.all.error = null;
      await app.tap(AsyncSectionKeys.retry);
      expect(_fieldText(tester, MenuEditKeys.name), '全身整体');
    });

    testWidgets('ないメニューの URL は、読み込めなかったものとして出す', (tester) async {
      await _openEdit(tester, 'no-such-menu');

      expect(find.byKey(AsyncSectionKeys.failed), findsOneWidget);
      expect(find.byKey(MenuEditKeys.save), findsNothing);
    });

    testWidgets('編集していない間にメニューが変わったら、新しい内容を出す。編集の途中なら入力を消さない', (
      tester,
    ) async {
      final menus = FakeMenuRepository();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      menus.all.emit([
        seedMenus.first.copyWith(priceYen: 6500),
        ...seedMenus.skip(1),
      ]);
      await tester.pumpAndSettle();
      expect(_fieldText(tester, MenuEditKeys.price), '6500');

      await app.enterText(MenuEditKeys.name, '全身整体 改');
      menus.all.emit([
        seedMenus.first.copyWith(priceYen: 7000),
        ...seedMenus.skip(1),
      ]);
      await tester.pumpAndSettle();

      expect(_fieldText(tester, MenuEditKeys.name), '全身整体 改');
      expect(_fieldText(tester, MenuEditKeys.price), '6500');
    });
  });

  group('保存したあとの、他の方の変更の反映', () {
    testWidgets('前後の空白や全角の数字で保存しても、保存した値の形にそろえ、他の方の変更が届いたら出す', (
      tester,
    ) async {
      final menus = FakeMenuRepository();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await app.enterText(MenuEditKeys.name, ' 全身整体 改 ');
      await app.enterText(MenuEditKeys.price, '６５００');
      await app.tap(MenuEditKeys.save);

      expect(_fieldText(tester, MenuEditKeys.name), '全身整体 改');
      expect(_fieldText(tester, MenuEditKeys.price), '6500');

      // 他の方が料金を変えて保存した。
      menus.all.emit([
        menus.all.value.first.copyWith(priceYen: 7000),
        ...menus.all.value.skip(1),
      ]);
      await tester.pumpAndSettle();

      expect(_fieldText(tester, MenuEditKeys.price), '7000');
    });
  });

  group('保存の処理中と失敗', () {
    testWidgets('保存の処理中は、ボタンと入力欄を押せず進行表示が出る。二度押しでも 1 回だけ保存する', (
      tester,
    ) async {
      final menus = FakeMenuRepository()..writeGate = Completer<void>();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await tester.tap(find.byKey(MenuEditKeys.save));
      await tester.pump();

      expect(find.byKey(MenuEditKeys.saving), findsOneWidget);
      expect(_saveEnabled(tester), isFalse);
      expect(_fieldEnabled(tester, MenuEditKeys.name), isFalse);
      expect(_fieldEnabled(tester, MenuEditKeys.price), isFalse);
      await tester.tap(find.byKey(MenuEditKeys.save));
      await tester.pump();
      expect(menus.writes, ['updateMenu:zenshin-60']);

      menus.writeGate!.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(MenuEditKeys.saving), findsNothing);
      expect(_saveEnabled(tester), isTrue);
      expect(_fieldEnabled(tester, MenuEditKeys.name), isTrue);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
      expect(app.location, AppRoutes.staffMenuEdit('zenshin-60'));
    });

    testWidgets('追加に失敗したら、書き込みの失敗の表示を出し、入力した内容を消さない', (tester) async {
      final semantics = tester.ensureSemantics();
      final menus = FakeMenuRepository()
        ..nextWriteError = const WriteNetworkException();
      final app = await _openNew(tester, menus: menus);
      await _fillRequired(app, minutes: 90);

      await app.tap(MenuEditKeys.save);

      expect(
        _textIn(
          WriteFeedbackKeys.failed,
          '保存できませんでした。通信状況を確認して、もう一度お試しください',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
        AppColors.danger,
      );
      expect(app.location, AppRoutes.staffMenuNew);
      expect(menus.all.value, seedMenus);
      expect(_fieldText(tester, MenuEditKeys.name), '腰の集中ケア');
      expect(_fieldText(tester, MenuEditKeys.price), '5000');
      expect(_selectedDurations(tester), {90});
      expect(_saveEnabled(tester), isTrue);

      // 失敗の表示が消えるのを待たずに、保存し直せる（#53。1 回目の失敗で
      // メニューはできていないので、追加になる）。
      await app.tap(MenuEditKeys.save);
      expect(menus.writes, ['addMenu:new-1', 'addMenu:new-1']);
      expect(menus.all.value, hasLength(seedMenus.length + 1));
      semantics.dispose();
    });

    testWidgets('失敗と出たのに実は保存されていたとき、もう一度保存しても同じメニューが 2 つできない', (
      tester,
    ) async {
      // 時間切れ（15 秒）で失敗と出たが、サーバーには書き込まれていた場合の再現。
      final menus = FakeMenuRepository()
        ..nextWriteErrorAfterApplied = const WriteNetworkException();
      final app = await _openNew(tester, menus: menus);
      await _fillRequired(app);

      await app.tap(MenuEditKeys.save);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(menus.all.value, hasLength(seedMenus.length + 1));

      await app.enterText(MenuEditKeys.price, '5500');
      await app.tap(MenuEditKeys.save);

      // 同じ ID への追加のやり直しになり、届いていたメニューを書き換える。
      expect(menus.writes, ['addMenu:new-1', 'addMenu:new-1']);
      expect(menus.all.value, hasLength(seedMenus.length + 1));
      expect(menus.all.value.last.priceYen, 5500);
      expect(find.byKey(WriteFeedbackKeys.succeeded), findsOneWidget);
    });

    testWidgets('編集の保存に失敗しても、入力した内容を消さない', (tester) async {
      final menus = FakeMenuRepository()
        ..nextWriteError = const WriteNetworkException();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await app.enterText(MenuEditKeys.name, '全身整体 改');
      await app.tap(MenuEditKeys.save);

      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(_fieldText(tester, MenuEditKeys.name), '全身整体 改');
      expect(menus.all.value, seedMenus);
    });

    testWidgets('認証の失効で保存できなかったら、D-11 のダイアログを出し、ボタンでログアウトしてログイン画面に移す', (
      tester,
    ) async {
      final menus = FakeMenuRepository()
        ..nextWriteError = const WriteSessionExpiredException();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await app.tap(MenuEditKeys.save);
      await acceptSessionExpired(app);

      expect(app.auth.calls, contains('signOut'));
      expect(app.location, AppRoutes.login);
    });

    testWidgets('保存の間に画面を離れても、認証の失効なら移った先で D-11 を出し、ボタンでログアウトする（#87 要件 36）', (
      tester,
    ) async {
      final menus = FakeMenuRepository()..writeGate = Completer<void>();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await tester.tap(find.byKey(MenuEditKeys.save));
      await tester.pump();
      await app.tap(AppTabKeys.staffReservations);
      expect(app.location, AppRoutes.staffReservations);
      menus
        ..nextWriteError = const WriteSessionExpiredException()
        ..writeGate!.complete();
      await tester.pumpAndSettle();

      expect(app.location, AppRoutes.staffReservations);
      await acceptSessionExpired(app);

      expect(app.auth.calls, contains('signOut'));
      expect(app.location, AppRoutes.login);
    });

    testWidgets('保存の間に画面を離れて失敗したら、移った先で「保存できませんでした。…」を出す', (
      tester,
    ) async {
      final menus = FakeMenuRepository()..writeGate = Completer<void>();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await tester.tap(find.byKey(MenuEditKeys.save));
      await tester.pump();
      await app.tap(AppTabKeys.staffReservations);
      menus
        ..nextWriteError = const WriteNetworkException()
        ..writeGate!.complete();
      await tester.pumpAndSettle();

      expect(app.location, AppRoutes.staffReservations);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);
      expect(app.auth.calls, isNot(contains('signOut')));
    });
  });

  group('メニューの削除', () {
    testWidgets('「このメニューを削除」で A-01 の確認を出し、「キャンセル」なら何もしない', (
      tester,
    ) async {
      final menus = FakeMenuRepository();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);
      // 題名には、入力の途中の名前ではなく、保存済みのメニュー名を出す。
      await tester.enterText(find.byKey(MenuEditKeys.name), '入力の途中');
      await tester.pump();

      await app.tap(MenuEditKeys.delete);
      expect(find.text('「全身整体」を削除しますか？'), findsOneWidget);
      expect(
        find.text('削除すると元に戻せません。\nすでに入っている予約はそのまま残ります。'),
        findsOneWidget,
      );
      expect(_textIn(DeleteMenuDialog.confirmKey, '削除する'), findsOneWidget);
      expect(_textIn(DeleteMenuDialog.backKey, 'キャンセル'), findsOneWidget);
      final dialog = tester.widget<AppDialog>(find.byType(AppDialog));
      expect(dialog.tone, AppDialogTone.danger);
      expect(dialog.icon, AppIconGlyph.trash);
      expect(dialog.details, isEmpty);
      await app.tap(DeleteMenuDialog.backKey);

      expect(find.byType(DeleteMenuDialog), findsNothing);
      expect(menus.writes, isEmpty);
      expect(menus.all.value, seedMenus);
      expect(app.location, AppRoutes.staffMenuEdit('zenshin-60'));
    });

    testWidgets('「削除する」で削除し、メニュー管理に戻って「削除しました」を出す', (tester) async {
      final menus = FakeMenuRepository();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await app.tap(MenuEditKeys.delete);
      await app.tap(DeleteMenuDialog.confirmKey);

      expect(menus.writes, ['deleteMenu:zenshin-60']);
      expect(
        [for (final menu in menus.all.value) menu.id],
        [
          'zenshin-90',
          'kata-kubi-30',
        ],
      );
      expect(app.location, AppRoutes.staffMenus);
      expect(_textIn(WriteFeedbackKeys.succeeded, '削除しました'), findsOneWidget);
      expect(find.byKey(AsyncSectionKeys.failed), findsNothing);
    });

    testWidgets('削除の処理中は、入力もボタンも押せない。終わる前にメニューが消えても「読み込めませんでした」にしない', (
      tester,
    ) async {
      final menus = FakeMenuRepository()..writeGate = Completer<void>();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await app.tap(MenuEditKeys.delete);
      await tester.tap(find.byKey(DeleteMenuDialog.confirmKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(_saveEnabled(tester), isFalse);
      expect(_buttonEnabled(tester, MenuEditKeys.delete), isFalse);
      expect(_fieldEnabled(tester, MenuEditKeys.name), isFalse);
      // 削除の結果より先に、メニューの消えた一覧が届いた。
      menus.all.emit(seedMenus.skip(1).toList());
      await tester.pump();
      expect(find.byKey(AsyncSectionKeys.failed), findsNothing);
      expect(find.byKey(MenuEditKeys.name), findsOneWidget);

      menus.writeGate!.complete();
      await tester.pumpAndSettle();

      expect(menus.writes, ['deleteMenu:zenshin-60']);
      expect(app.location, AppRoutes.staffMenus);
    });

    testWidgets('削除に失敗したら、「削除できませんでした。…」を出し、画面に残る', (tester) async {
      final menus = FakeMenuRepository()
        ..nextWriteError = const WriteNetworkException();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await app.tap(MenuEditKeys.delete);
      await app.tap(DeleteMenuDialog.confirmKey);

      expect(
        _textIn(
          WriteFeedbackKeys.failed,
          '削除できませんでした。通信状況を確認して、もう一度お試しください',
        ),
        findsOneWidget,
      );
      expect(menus.all.value, seedMenus);
      expect(app.location, AppRoutes.staffMenuEdit('zenshin-60'));
      expect(_buttonEnabled(tester, MenuEditKeys.delete), isTrue);
      expect(_saveEnabled(tester), isTrue);
    });

    testWidgets('認証の失効で削除できなかったら、D-11 のダイアログを出し、ボタンでログアウトしてログイン画面に移す', (
      tester,
    ) async {
      final menus = FakeMenuRepository()
        ..nextWriteError = const WriteSessionExpiredException();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await app.tap(MenuEditKeys.delete);
      await app.tap(DeleteMenuDialog.confirmKey);
      await acceptSessionExpired(app);

      expect(app.auth.calls, contains('signOut'));
      expect(app.location, AppRoutes.login);
    });

    testWidgets('失敗と出ても、メニューが一覧から消えていたら（実はサーバーに届いていたら）、削除できたものとしてメニュー管理に戻す', (
      tester,
    ) async {
      final menus = FakeMenuRepository()
        ..nextWriteErrorAfterApplied = const WriteNetworkException();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await app.tap(MenuEditKeys.delete);
      await app.tap(DeleteMenuDialog.confirmKey);

      expect(app.location, AppRoutes.staffMenus);
      expect(_textIn(WriteFeedbackKeys.succeeded, '削除しました'), findsOneWidget);
      expect(find.byKey(WriteFeedbackKeys.failed), findsNothing);
      expect(find.byKey(AsyncSectionKeys.failed), findsNothing);
    });

    testWidgets('失敗と出たあとに、メニューの消えた一覧が届いたら、削除できたものとしてメニュー管理に戻す', (
      tester,
    ) async {
      final menus = FakeMenuRepository()
        ..nextWriteError = const WriteNetworkException();
      final app = await _openEdit(tester, 'zenshin-60', menus: menus);

      await app.tap(MenuEditKeys.delete);
      await app.tap(DeleteMenuDialog.confirmKey);
      expect(find.byKey(WriteFeedbackKeys.failed), findsOneWidget);

      // サーバーには届いていて、あとから消えた一覧が届いた。
      menus.all.emit(seedMenus.skip(1).toList());
      await tester.pumpAndSettle();

      expect(app.location, AppRoutes.staffMenus);
      expect(_textIn(WriteFeedbackKeys.succeeded, '削除しました'), findsOneWidget);
      expect(find.byKey(AsyncSectionKeys.failed), findsNothing);
    });

    group('処理中に画面を離れたとき', () {
      /// 削除を始め、終わる前に下のタブで「予約一覧」に移る。
      Future<(AppHarness, FakeMenuRepository)> leaveWhileDeleting(
        WidgetTester tester, {
        Exception? error,
      }) async {
        final menus = FakeMenuRepository()..writeGate = Completer<void>();
        final app = await _openEdit(tester, 'zenshin-60', menus: menus);
        await app.tap(MenuEditKeys.delete);
        await app.tap(DeleteMenuDialog.confirmKey);
        await app.tap(AppTabKeys.staffReservations);
        expect(app.location, AppRoutes.staffReservations);
        menus.nextWriteError = error;
        menus.writeGate!.complete();
        await tester.pumpAndSettle();
        return (app, menus);
      }

      testWidgets('削除が終わっても、メニュー管理に連れ戻さず、「削除しました」だけを出す', (tester) async {
        final (app, menus) = await leaveWhileDeleting(tester);

        expect(menus.writes, ['deleteMenu:zenshin-60']);
        expect(app.location, AppRoutes.staffReservations);
        expect(_textIn(WriteFeedbackKeys.succeeded, '削除しました'), findsOneWidget);
      });

      testWidgets('削除に失敗したら、移った先の画面で「削除できませんでした。…」を出す', (tester) async {
        final (app, menus) = await leaveWhileDeleting(
          tester,
          error: const WriteNetworkException(),
        );

        expect(menus.all.value, seedMenus);
        expect(app.location, AppRoutes.staffReservations);
        expect(
          _textIn(
            WriteFeedbackKeys.failed,
            '削除できませんでした。通信状況を確認して、もう一度お試しください',
          ),
          findsOneWidget,
        );
      });

      testWidgets('認証の失効で削除できなかったら、D-11 のダイアログを出し、ボタンでログアウトしてログイン画面に移す', (
        tester,
      ) async {
        final (app, _) = await leaveWhileDeleting(
          tester,
          error: const WriteSessionExpiredException(),
        );
        // 移った先の画面の上に出る。
        expect(app.location, AppRoutes.staffReservations);
        await acceptSessionExpired(app);

        expect(app.auth.calls, contains('signOut'));
        expect(app.location, AppRoutes.login);
      });
    });

    testWidgets('追加の画面では、保存したあとに「このメニューを削除」が出て、追加したメニューを削除できる', (
      tester,
    ) async {
      final menus = FakeMenuRepository();
      final app = await _openNew(tester, menus: menus);
      await _fillRequired(app);
      await app.tap(MenuEditKeys.save);
      expect(menus.all.value, hasLength(seedMenus.length + 1));

      await app.tap(MenuEditKeys.delete);
      await app.tap(DeleteMenuDialog.confirmKey);

      expect(menus.writes, ['addMenu:new-1', 'deleteMenu:new-1']);
      expect(menus.all.value, seedMenus);
      expect(app.location, AppRoutes.staffMenus);
    });
  });

  group('閉じている途中に、もう一度開いたとき', () {
    /// メニュー管理に戻り、閉じるアニメーションが終わる前に、[location] をもう一度開く。
    Future<void> reopenWhileClosing(
      WidgetTester tester,
      AppHarness app,
      String location,
    ) async {
      app.router.go(AppRoutes.staffMenus);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      app.router.go(location);
      await tester.pumpAndSettle();
    }

    testWidgets('追加の画面は、前の画面の入力と ID を引き継がず、空の入力で開き、新しい ID に書く', (
      tester,
    ) async {
      final menus = FakeMenuRepository();
      final app = await _openNew(tester, menus: menus);
      await _fillRequired(app, name: '前のメニュー');
      await app.tap(MenuEditKeys.save);

      await reopenWhileClosing(tester, app, AppRoutes.staffMenuNew);

      expect(_fieldText(tester, MenuEditKeys.name), isEmpty);
      expect(find.byKey(MenuEditKeys.delete), findsNothing);

      await _fillRequired(app, name: '次のメニュー');
      await app.tap(MenuEditKeys.save);

      expect(menus.writes, ['addMenu:new-1', 'addMenu:new-2']);
    });

    testWidgets('編集の画面は、前の画面の編集の途中の入力を引き継がず、保存済みの内容で開く', (
      tester,
    ) async {
      final menu = seedMenus.first;
      final app = await _openEdit(tester, menu.id);
      await app.enterText(MenuEditKeys.name, '編集の途中');

      await reopenWhileClosing(tester, app, AppRoutes.staffMenuEdit(menu.id));

      expect(_fieldText(tester, MenuEditKeys.name), menu.name);
    });
  });
}
