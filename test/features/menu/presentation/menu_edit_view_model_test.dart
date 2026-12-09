// メニュー登録の ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、偽物のリポジトリで、表示する値と操作を確かめる。
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_input.dart';
import 'package:reservation_app/features/menu/presentation/menu_edit_view_model.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fixed_clock.dart';
import '../../../support/recording_logger.dart';

const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

/// 編集するメニュー（初期データの最初のもの）。
final Menu _menu = seedMenus.first;

/// ViewModel を動かす準備。[menuId] が `null` なら追加、あればそのメニューの編集。
class _Subject {
  _Subject({this.menuId, FakeMenuRepository? menus, FakeAuthRepository? auth})
    : menus = menus ?? FakeMenuRepository(),
      auth = auth ?? FakeAuthRepository(signedInUser: _staff) {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(menus: this.menus, auth: this.auth),
        clockProvider.overrideWithValue(
          FixedClock(DateTime.parse('2026-11-12T09:00:00+09:00')),
        ),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
    open();
  }

  final String? menuId;

  /// 開いた画面（画面の State が作る、画面ごとに違う値）。
  final page = Object();
  final FakeMenuRepository menus;
  final FakeAuthRepository auth;
  final logger = RecordingLogger();
  late final ProviderContainer container;
  late ProviderSubscription<MenuEditUiState> subscription;

  /// 画面を開く。画面が開いている間と同じく、購読を続ける（自動で破棄されないように）。
  void open() => subscription = container.listen(
    menuEditViewModelProvider(menuId, page),
    (_, _) {},
  );

  /// 画面を閉じる（ViewModel は自動で破棄される）。
  void close() => subscription.close();

  MenuEditUiState get state =>
      container.read(menuEditViewModelProvider(menuId, page));

  MenuEditViewModel get viewModel =>
      container.read(menuEditViewModelProvider(menuId, page).notifier);

  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  /// 必須の項目（名前・所要時間・料金）を入れる。
  void fillRequired({
    String name = '腰の集中ケア',
    int minutes = 60,
    String price = '5000',
  }) {
    viewModel
      ..editName(name)
      ..selectDuration(minutes)
      ..editPrice(price);
  }
}

void main() {
  _newMenuTests();
  _editTests();
  _inputTests();
  _saveTests();
  _deleteTests();
  _sessionExpiredTests();
}

void _newMenuTests() {
  group('追加の画面', () {
    test('空の入力で出し、メニューの一覧は読まない。削除はない', () {
      final subject = _Subject();

      expect(subject.state.draft, MenuDraft.empty);
      expect(subject.state.menus, isNull);
      expect(subject.state.exists, isFalse);
      expect(subject.menus.all.listenCount, 0);
    });

    test('新しいメニューの ID は、開いたときに決め、保存のやり直しや続けての保存でも同じ ID に書く', () async {
      final subject = _Subject()..fillRequired();
      subject.menus.nextWriteError = const WriteNetworkException();

      await subject.viewModel.save();
      // 入力で表示する値が作り直されても、ID は変えない。
      subject.viewModel.editName('腰の集中ケア（改）');
      await subject.viewModel.save();

      expect(subject.menus.writes, ['addMenu:new-1', 'addMenu:new-1']);
    });

    test('開いた画面ごとに、別の ID と入力を持つ（閉じている途中に、もう一度開いたとき）', () async {
      final subject = _Subject()..fillRequired(name: '前のメニュー');
      await subject.viewModel.save();

      // 前の画面が閉じきる前に、もう一度開いた。
      final page = Object();
      final provider = menuEditViewModelProvider(null, page);
      subject.container.listen(provider, (_, _) {});
      final viewModel = subject.container.read(provider.notifier)
        ..editName('次のメニュー')
        ..selectDuration(30)
        ..editPrice('3000');

      expect(subject.container.read(provider).exists, isFalse);
      expect(await viewModel.save(), const MenuSaveResult.succeeded());
      expect(subject.menus.writes, ['addMenu:new-1', 'addMenu:new-2']);
    });
  });
}

void _editTests() {
  group('編集の画面', () {
    test('メニューの一覧が届くまでは、読み込み中で、入力はない', () {
      final subject = _Subject(
        menuId: _menu.id,
        menus: FakeMenuRepository()..all.hold = true,
      );

      expect(subject.state.menus?.isLoading, isTrue);
      expect(subject.state.draft, isNull);
      expect(subject.state.exists, isTrue);
    });

    test('届いたら、そのメニューの値を入力にし、保存済みの名前を持つ', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();

      expect(subject.state.menus?.value, seedMenus);
      expect(subject.state.hasMenu, isTrue);
      expect(subject.state.draft, MenuDraft.fromMenu(_menu));
      expect(subject.state.savedName, _menu.name);
    });

    test('ないメニュー（URL の誤りなど）は、メニューがないとする', () async {
      final subject = _Subject(menuId: 'missing');
      await subject.settle();

      expect(subject.state.hasMenu, isFalse);
      expect(subject.state.draft, isNull);
    });

    test('読めなければ、読み込みの失敗。再試行で読み直す', () async {
      final subject = _Subject(
        menuId: _menu.id,
        menus: FakeMenuRepository()..all.error = Exception('offline'),
      );
      await subject.settle();

      expect(subject.state.menus?.hasError, isTrue);

      subject.menus.all.error = null;
      subject.viewModel.retry();
      await subject.settle();

      expect(subject.state.menus?.hasError, isFalse);
      expect(subject.state.draft, MenuDraft.fromMenu(_menu));
    });

    test('編集していなければ、ほかの方が変えた内容を入力に出す', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();

      final changed = _menu.copyWith(name: '全身整体（改）', priceYen: 6500);
      subject.menus.all.emit([changed, ...seedMenus.skip(1)]);
      await subject.settle();

      expect(subject.state.draft, MenuDraft.fromMenu(changed));
      expect(subject.state.savedName, changed.name);
    });

    test('編集の途中なら、ほかの方が変えても、入力を消さない', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      subject.viewModel.editName('全身整体（編集中）');

      final changed = _menu.copyWith(priceYen: 6500);
      subject.menus.all.emit([changed, ...seedMenus.skip(1)]);
      await subject.settle();

      expect(subject.state.draft?.name, '全身整体（編集中）');
      expect(subject.state.draft?.priceText, '6000');
      expect(subject.state.savedName, changed.name);
    });
  });
}

void _inputTests() {
  group('入力', () {
    test('名前・所要時間・料金がそろうまで、保存できない', () {
      final subject = _Subject();
      expect(subject.state.canSave, isFalse);

      subject.viewModel.editName('腰の集中ケア');
      expect(subject.state.canSave, isFalse);
      subject.viewModel.selectDuration(60);
      expect(subject.state.canSave, isFalse);
      subject.viewModel.editPrice('5000');
      expect(subject.state.canSave, isTrue);
    });

    test('名前の文字数は、前後の空白を除いて数える。多すぎれば誤り。空は誤りにしない', () {
      final subject = _Subject();

      expect(subject.state.nameLength, 0);
      expect(subject.state.nameInvalid, isFalse);

      subject.viewModel.editName('  腰  ');
      expect(subject.state.nameLength, 1);
      expect(subject.state.nameInvalid, isFalse);

      subject.viewModel.editName('あ' * (menuNameMaxLength + 1));
      expect(subject.state.nameLength, menuNameMaxLength + 1);
      expect(subject.state.nameInvalid, isTrue);
    });

    test('料金は、入れていて 0 以上の整数でなければ誤り', () {
      final subject = _Subject();
      expect(subject.state.priceInvalid, isFalse);

      subject.viewModel.editPrice('abc');
      expect(subject.state.priceInvalid, isTrue);

      subject.viewModel.editPrice('５０００');
      expect(subject.state.priceInvalid, isFalse);
    });

    test('同じ値を入れても、表示する値を作り直さない', () {
      final subject = _Subject();
      final before = subject.state;

      subject.viewModel.editName('');

      expect(identical(subject.state, before), isTrue);
    });
  });
}

void _saveTests() {
  group('保存', () {
    test('追加できたら成功を返し、保存済みになって、入力を保存した値の形にそろえる', () async {
      final subject = _Subject()..fillRequired(name: ' 腰の集中ケア ', price: '５０００');

      final result = await subject.viewModel.save();

      expect(result, const MenuSaveResult.succeeded());
      expect(subject.menus.writes, ['addMenu:new-1']);
      expect(subject.state.exists, isTrue);
      expect(subject.state.draft?.name, '腰の集中ケア');
      expect(subject.state.draft?.priceText, '5000');
      expect(subject.state.savedName, '腰の集中ケア');
    });

    test('保存済みのメニューは、編集として書く', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      subject.viewModel.editPrice('6500');

      final result = await subject.viewModel.save();

      expect(result, const MenuSaveResult.succeeded());
      expect(subject.menus.writes, ['updateMenu:${_menu.id}']);
    });

    test('追加のあとの保存は、編集として同じ ID に書く', () async {
      final subject = _Subject()..fillRequired();
      await subject.viewModel.save();

      subject.viewModel.editPrice('5500');
      await subject.viewModel.save();

      expect(subject.menus.writes, ['addMenu:new-1', 'updateMenu:new-1']);
    });

    test('前後の空白や全角の数字で保存しても、保存した値の形にそろえ、他の方の変更が届いたら入力に出す', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      subject.viewModel
        ..editName(' ${_menu.name} 改 ')
        ..editPrice('６５００');
      await subject.viewModel.save();
      await subject.settle();
      expect(subject.state.draft?.name, '${_menu.name} 改');
      expect(subject.state.draft?.priceText, '6500');

      // 他の方が料金を変えて保存した。
      subject.menus.all.emit([
        subject.menus.all.value.first.copyWith(priceYen: 7000),
        ...subject.menus.all.value.skip(1),
      ]);
      await subject.settle();

      expect(subject.state.draft?.priceText, '7000');
    });

    test('失敗したら、失敗（WriteException）を返し、記録する。保存済みにはしない', () async {
      final subject = _Subject()..fillRequired();
      subject.menus.nextWriteError = const WriteNetworkException();

      final result = await subject.viewModel.save();

      expect(result, isA<MenuSaveFailed>());
      expect(
        (result! as MenuSaveFailed).error,
        isA<WriteNetworkException>(),
      );
      expect(subject.state.exists, isFalse);
      expect(subject.state.saving, isFalse);
      expect(subject.logger.errors, ['メニュー new-1 を追加できませんでした']);
    });

    test('入力が保存できないときは、書き込まずに null', () async {
      final subject = _Subject();
      subject.viewModel.editName('腰の集中ケア');

      expect(await subject.viewModel.save(), isNull);
      expect(subject.menus.writes, isEmpty);
    });

    test('処理中は saving で、保存できない。二度目の呼び出しは何もせず null（書き込みは 1 回）', () async {
      final subject = _Subject()..fillRequired();
      subject.menus.writeGate = Completer<void>();

      final first = subject.viewModel.save();
      expect(subject.state.saving, isTrue);
      expect(subject.state.busy, isTrue);
      expect(subject.state.canSave, isFalse);
      expect(subject.state.deleting, isFalse);

      expect(await subject.viewModel.save(), isNull);

      subject.menus.writeGate!.complete();
      expect(await first, const MenuSaveResult.succeeded());
      expect(subject.menus.writes, ['addMenu:new-1']);
      expect(subject.state.saving, isFalse);
    });

    test('処理中にメニューの一覧が更新されても、処理中のまま', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      subject.viewModel.editPrice('6500');
      subject.menus.writeGate = Completer<void>();

      final saving = subject.viewModel.save();
      subject.menus.all.emit([...seedMenus]);
      await subject.settle();

      expect(subject.state.saving, isTrue);
      expect(await subject.viewModel.save(), isNull);

      subject.menus.writeGate!.complete();
      await saving;
      expect(subject.menus.writes, ['updateMenu:${_menu.id}']);
    });

    test('保存の間に画面を閉じても、書き込みは続け、結果を返す', () async {
      final subject = _Subject()..fillRequired();
      subject.menus.writeGate = Completer<void>();

      final saving = subject.viewModel.save();
      subject.close();
      await subject.settle();
      subject.menus.writeGate!.complete();

      expect(await saving, const MenuSaveResult.succeeded());
      expect(subject.menus.all.value.last.name, '腰の集中ケア');
    });
  });
}

void _deleteTests() {
  group('削除', () {
    test('削除できたら成功を返す。消えた一覧が届いても、メニューがあるものとする', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();

      final result = await subject.viewModel.delete();
      await subject.settle();

      expect(result, const MenuDeleteResult.succeeded());
      expect(subject.menus.writes, ['deleteMenu:${_menu.id}']);
      // メニュー管理に戻るまで、入力の欄を出したままにする。
      expect(subject.state.hasMenu, isTrue);
      expect(subject.state.deleting, isFalse);
    });

    test('失敗したら、失敗（WriteException）を返し、記録する', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      subject.menus.nextWriteError = const WriteNetworkException();

      final result = await subject.viewModel.delete();

      expect(result, isA<MenuDeleteFailed>());
      expect(
        (result! as MenuDeleteFailed).error,
        isA<WriteNetworkException>(),
      );
      expect(subject.state.deleting, isFalse);
      expect(subject.state.hasMenu, isTrue);
      expect(subject.logger.errors, ['メニュー ${_menu.id} を削除できませんでした']);
    });

    test('失敗と出たが、メニューがもう一覧にないなら、消えていたと返す', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      subject.menus
        ..writeGate = Completer<void>()
        ..nextWriteError = const WriteNetworkException();

      final deleting = subject.viewModel.delete();
      // 時間切れで失敗と出る前に、メニューの消えた一覧が届いた（削除は届いていた）。
      subject.menus.all.emit([...seedMenus.skip(1)]);
      await subject.settle();
      expect(subject.state.hasMenu, isTrue);
      subject.menus.writeGate!.complete();
      final result = await deleting;

      expect(result, isA<MenuDeleteGoneAfterFailure>());
      // 画面が結果を見て戻るので、届いた一覧からは知らせない（二度戻らない）。
      expect(subject.state.deletedAfterFailure, isFalse);
      expect(subject.state.hasMenu, isTrue);
    });

    test('失敗と出たあとで、メニューの消えた一覧が届いたら、消えていたと知らせる', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      subject.menus.nextWriteError = const WriteNetworkException();
      await subject.viewModel.delete();
      expect(subject.state.deletedAfterFailure, isFalse);

      // 実はサーバーに届いていて、あとからメニューの消えた一覧が届いた。
      subject.menus.all.emit([...seedMenus.skip(1)]);
      await subject.settle();
      expect(subject.state.deletedAfterFailure, isTrue);
      expect(subject.state.hasMenu, isFalse);

      // 画面がメニュー管理に戻る間は、入力の欄を出したままにする。
      subject.viewModel.leaveAfterDeleted();
      expect(subject.state.deletedAfterFailure, isFalse);
      expect(subject.state.hasMenu, isTrue);
    });

    test('追加の画面で保存したメニューは、削除に失敗したとき、一覧に残っていれば失敗と返す（#217）', () async {
      final subject = _Subject();
      // 追加の画面はメニュー管理の子のルートなので、下のメニュー管理が一覧を読んでいる。
      subject.container.listen(staffMenusProvider, (_, _) {});
      await subject.settle();
      subject.fillRequired();
      await subject.viewModel.save();
      await subject.settle();
      final addedId = subject.menus.all.value.last.id;
      subject.menus.nextWriteError = const WriteNetworkException();

      final result = await subject.viewModel.delete();

      expect(result, isA<MenuDeleteFailed>());
      expect(subject.menus.all.value.map((menu) => menu.id), contains(addedId));
    });

    test('追加の画面で保存したメニューは、そのまま削除できる', () async {
      final subject = _Subject()..fillRequired();
      await subject.viewModel.save();

      final result = await subject.viewModel.delete();

      expect(result, const MenuDeleteResult.succeeded());
      expect(subject.menus.writes, ['addMenu:new-1', 'deleteMenu:new-1']);
      expect(subject.menus.all.value, seedMenus);
    });

    test('認証の失効で失敗したあとは、メニューの消えた一覧が届いても、消えていたとしない', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      subject.menus.nextWriteError = const WriteSessionExpiredException();
      await subject.viewModel.delete();

      subject.menus.all.emit([...seedMenus.skip(1)]);
      await subject.settle();

      expect(subject.state.deletedAfterFailure, isFalse);
    });

    test('処理中は deleting で、二度目の呼び出しは何もせず null（書き込みは 1 回）。保存の処理中とは別', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      subject.menus.writeGate = Completer<void>();

      final first = subject.viewModel.delete();
      expect(subject.state.deleting, isTrue);
      expect(subject.state.busy, isTrue);
      expect(subject.state.saving, isFalse);

      expect(await subject.viewModel.delete(), isNull);

      subject.menus.writeGate!.complete();
      expect(await first, const MenuDeleteResult.succeeded());
      expect(subject.menus.writes, ['deleteMenu:${_menu.id}']);
    });

    test('保存の処理中も、削除は保存と別に動く（保存の処理中の値で止めない）', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      subject.viewModel.editPrice('6500');
      subject.menus.writeGate = Completer<void>();

      final saving = subject.viewModel.save();
      final deleting = subject.viewModel.delete();
      expect(subject.state.saving, isTrue);
      expect(subject.state.deleting, isTrue);

      subject.menus.writeGate!.complete();
      await saving;
      await deleting;
      expect(subject.menus.writes, [
        'updateMenu:${_menu.id}',
        'deleteMenu:${_menu.id}',
      ]);
    });

    test('処理中にメニューの一覧が更新されても、処理中のまま', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      subject.menus.writeGate = Completer<void>();

      final deleting = subject.viewModel.delete();
      subject.menus.all.emit([...seedMenus]);
      await subject.settle();

      expect(subject.state.deleting, isTrue);
      expect(await subject.viewModel.delete(), isNull);

      subject.menus.writeGate!.complete();
      await deleting;
    });

    test('削除の間に画面を閉じても、書き込みは続け、結果を返す', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      subject.menus.writeGate = Completer<void>();

      final deleting = subject.viewModel.delete();
      subject.close();
      await subject.settle();
      subject.menus.writeGate!.complete();

      expect(await deleting, const MenuDeleteResult.succeeded());
      expect(subject.menus.all.value, isNot(contains(_menu)));
    });
  });
}

void _sessionExpiredTests() {
  group('認証の失効のあとのログアウト', () {
    test('ログアウトする', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();

      await subject.viewModel.signOutAfterSessionExpired();

      expect(subject.auth.calls, contains('signOut'));
    });

    test('画面を閉じたあとでも呼べる', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      final viewModel = subject.viewModel;
      subject.close();
      await subject.settle();
      expect(
        subject.container.exists(
          menuEditViewModelProvider(_menu.id, subject.page),
        ),
        isFalse,
      );

      await viewModel.signOutAfterSessionExpired();

      expect(subject.auth.calls, contains('signOut'));
    });

    test('ログアウトに失敗したら、記録して投げる', () async {
      final subject = _Subject(menuId: _menu.id);
      await subject.settle();
      subject.auth.signOutError = const AuthNetworkException();

      await expectLater(
        subject.viewModel.signOutAfterSessionExpired(),
        throwsA(isA<AuthNetworkException>()),
      );
      expect(subject.logger.errors, ['認証の失効のあと、ログアウトできませんでした']);
    });
  });
}
