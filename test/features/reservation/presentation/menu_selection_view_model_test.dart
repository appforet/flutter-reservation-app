// メニュー選択の ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、偽物のリポジトリで、表示する値と操作を確かめる。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_view_model.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_menu_repository.dart';

/// 日本時間 2026-11-13（金）10:00。
final DateTime _friday10 = DateTime.parse('2026-11-13T10:00:00+09:00');

/// ViewModel を動かす準備。
class _Subject {
  _Subject({List<Menu> menus = seedMenus, bool hold = false, Object? error})
    : menus = FakeMenuRepository(menus: menus)
        ..all.hold = hold
        ..all.error = error {
    container = ProviderContainer.test(
      overrides: fakeRepositoryOverrides(menus: this.menus),
    );
    // 画面を開く。画面が開いている間と同じく、購読を続ける（自動で破棄されないように）。
    container.listen(menuSelectionViewModelProvider, (_, _) {});
  }

  final FakeMenuRepository menus;
  late final ProviderContainer container;

  AsyncValue<MenuSelectionUiState> get state =>
      container.read(menuSelectionViewModelProvider);

  MenuSelectionViewModel get viewModel =>
      container.read(menuSelectionViewModelProvider.notifier);

  ReservationDraft get draft => container.read(reservationFlowProvider);

  /// メニューが届くまで待つ。
  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

void main() {
  group('表示する値', () {
    test('メニューが届くまでは、読み込み中', () {
      final subject = _Subject(hold: true);

      expect(subject.state.isLoading, isTrue);
    });

    test('読めないときは、失敗。再試行で読み直す', () async {
      final subject = _Subject(error: Exception('unavailable'));
      await subject.settle();
      expect(subject.state.hasError, isTrue);

      subject.menus.all.error = null;
      subject.viewModel.retryMenus();
      await subject.settle();

      expect(subject.state.hasError, isFalse);
      expect(subject.state.requireValue.menus, seedMenus);
    });

    test('公開中のメニューがないときは、空', () async {
      final subject = _Subject(
        menus: [seedMenus.first.copyWith(isPublished: false)],
      );
      await subject.settle();

      expect(subject.state.requireValue.menus, isEmpty);
    });

    test('公開中のメニューを出す。まだ選んでいない', () async {
      final subject = _Subject();
      await subject.settle();

      expect(subject.state.requireValue.menus, seedMenus);
      expect(subject.state.requireValue.selected, isNull);
    });

    test('選んだメニューを、今の公開中のメニューで出す', () async {
      final subject = _Subject();
      await subject.settle();

      subject.viewModel.selectMenu(seedMenus[1]);
      final updated = seedMenus[1].copyWith(priceYen: 9000);
      subject.menus.all.emit([seedMenus[0], updated, seedMenus[2]]);
      await subject.settle();

      expect(subject.state.requireValue.selected, updated);
      expect(subject.draft.menu, seedMenus[1]);
    });

    test('選んだあとに非公開になったメニューは、選んでいないことにする', () async {
      final subject = _Subject();
      await subject.settle();

      subject.viewModel.selectMenu(seedMenus[1]);
      subject.menus.all.emit([
        seedMenus[0],
        seedMenus[1].copyWith(isPublished: false),
        seedMenus[2],
      ]);
      await subject.settle();

      expect(subject.state.requireValue.selected, isNull);
    });

    test('予約が完了した流れのメニューは、選んでいないことにする', () async {
      final subject = _Subject();
      await subject.settle();
      subject.container.read(reservationFlowProvider.notifier)
        ..selectMenu(seedMenus[0])
        ..selectStartAt(_friday10)
        ..complete();
      await subject.settle();

      expect(subject.state.requireValue.selected, isNull);
    });
  });

  group('操作', () {
    test('予約の流れを最初からやり直す', () async {
      final subject = _Subject();
      await subject.settle();
      subject.container.read(reservationFlowProvider.notifier)
        ..selectMenu(seedMenus[0])
        ..selectStartAt(_friday10);

      subject.viewModel.restartFlow();
      await subject.settle();

      expect(subject.draft, const ReservationDraft());
      expect(subject.state.requireValue.selected, isNull);
    });

    test('メニューの ID で始める: メニューが届く前は、何もしない（null）', () {
      final subject = _Subject(hold: true);

      expect(subject.viewModel.startWith('zenshin-90'), isNull);
      expect(subject.draft.menu, isNull);
    });

    test('メニューの ID で始める: 見つかれば、前の選択を消してそのメニューを選ぶ', () async {
      final subject = _Subject();
      await subject.settle();
      subject.container.read(reservationFlowProvider.notifier)
        ..selectMenu(seedMenus[1])
        ..selectStartAt(_friday10);

      expect(subject.viewModel.startWith('zenshin-90'), isTrue);

      expect(subject.draft, ReservationDraft(menu: seedMenus[1]));
    });

    test('メニューの ID で始める: 見つからない・非公開なら、選ばない（false）', () async {
      final subject = _Subject(
        menus: [seedMenus[0], seedMenus[1].copyWith(isPublished: false)],
      );
      await subject.settle();

      expect(subject.viewModel.startWith('zenshin-90'), isFalse);
      expect(subject.viewModel.startWith('nothing'), isFalse);
      expect(subject.draft.menu, isNull);
    });
  });
}
