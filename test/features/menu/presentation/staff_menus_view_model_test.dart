// メニュー管理の ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、偽物のリポジトリで、表示する値と操作を確かめる。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/features/menu/presentation/staff_menus_view_model.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fixed_clock.dart';

/// ViewModel を動かす準備。
class _Subject {
  _Subject({FakeMenuRepository? menus})
    : menus = menus ?? FakeMenuRepository() {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(menus: this.menus),
        clockProvider.overrideWithValue(
          FixedClock(DateTime.parse('2026-11-12T09:00:00+09:00')),
        ),
      ],
    );
    // 画面が開いている間と同じく、購読を続ける（自動で破棄されないように）。
    container.listen(staffMenusViewModelProvider, (_, _) {});
  }

  final FakeMenuRepository menus;
  late final ProviderContainer container;

  StaffMenusUiState get state => container.read(staffMenusViewModelProvider);

  StaffMenusViewModel get viewModel =>
      container.read(staffMenusViewModelProvider.notifier);

  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

void main() {
  group('表示する値', () {
    test('届くまでは、読み込み中', () {
      final subject = _Subject(menus: FakeMenuRepository()..all.hold = true);

      expect(subject.state.menus.isLoading, isTrue);
    });

    test('届いたら、非公開のものも含めて、追加した順に出す（要件 55・56）', () async {
      final menus = [
        seedMenus.first,
        seedMenus[1].copyWith(isPublished: false),
        seedMenus.last,
      ];
      final subject = _Subject(menus: FakeMenuRepository(menus: menus));
      await subject.settle();

      expect(subject.state.menus.value, menus);
    });

    test('メニューがなければ、空の一覧', () async {
      final subject = _Subject(menus: FakeMenuRepository(menus: const []));
      await subject.settle();

      expect(subject.state.menus.value, isEmpty);
    });

    test('読めなければ、読み込みの失敗', () async {
      final subject = _Subject(
        menus: FakeMenuRepository()..all.error = Exception('offline'),
      );
      await subject.settle();

      expect(subject.state.menus.hasError, isTrue);
    });

    test('ほかの方が変えたら、表示も変わる', () async {
      final subject = _Subject();
      await subject.settle();

      subject.menus.all.emit([seedMenus.first]);
      await subject.settle();

      expect(subject.state.menus.value, [seedMenus.first]);
    });
  });

  group('操作', () {
    test('再試行で読み直す。読めれば失敗は消える', () async {
      final subject = _Subject(
        menus: FakeMenuRepository()..all.error = Exception('offline'),
      );
      await subject.settle();
      final listened = subject.menus.all.listenCount;

      subject.menus.all.error = null;
      subject.viewModel.retry();
      await subject.settle();

      expect(subject.menus.all.listenCount, listened + 1);
      expect(subject.state.menus.value, seedMenus);
    });
  });
}
