// 完了の ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、予約の流れと固定の時計で、表示する値を確かめる。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_complete_view_model.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_menu_repository.dart';
import '../../../support/fixed_clock.dart';

/// 日本時間 2026-12-31（木）20:00。
final DateTime _now = DateTime.parse('2026-12-31T20:00:00+09:00');

ProviderContainer _container() => ProviderContainer.test(
  overrides: [
    ...fakeRepositoryOverrides(),
    clockProvider.overrideWithValue(FixedClock(_now)),
  ],
);

void main() {
  test('予約の流れが完了していないとき（メニュー・日時がない）は、null', () {
    final container = _container();

    expect(container.read(reservationCompleteViewModelProvider), isNull);
  });

  test('選んだメニューと日時を出す。今年の予約は、日時に年を付けない', () {
    final container = _container();
    final startAt = DateTime.parse('2026-12-31T21:00:00+09:00');
    container.read(reservationFlowProvider.notifier)
      ..selectMenu(seedMenus.first)
      ..selectStartAt(startAt)
      ..complete();

    final state = container.read(reservationCompleteViewModelProvider)!;

    expect(state.menu, seedMenus.first);
    expect(state.startAt, startAt);
    expect(state.showsYear, isFalse);
  });

  test('年をまたぐ予約（予約日の年が今年と違う）は、日時に年を付ける', () {
    final container = _container();
    container.read(reservationFlowProvider.notifier)
      ..selectMenu(seedMenus.first)
      ..selectStartAt(DateTime.parse('2027-01-05T10:00:00+09:00'))
      ..complete();

    expect(
      container.read(reservationCompleteViewModelProvider)!.showsYear,
      isTrue,
    );
  });
}
