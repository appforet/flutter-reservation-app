import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';

import '../../../support/fake_menu_repository.dart';

void main() {
  final startAt = DateTime.utc(2026, 11, 13, 1);

  test('同じメニュー（同じ ID）を選び直すと、内容が変わっていても日時は残る', () {
    final container = ProviderContainer.test();
    final flow = container.read(reservationFlowProvider.notifier)
      ..selectMenu(seedMenus[0])
      ..selectStartAt(startAt);

    // 選んでいる間に、スタッフが料金を変えた。
    final updated = seedMenus[0].copyWith(priceYen: 6500);
    flow.selectMenu(updated);

    final draft = container.read(reservationFlowProvider);
    expect(draft.menu, updated);
    expect(draft.startAt, startAt);
  });

  test('別のメニューを選ぶと、日時は外れる', () {
    final container = ProviderContainer.test();
    container.read(reservationFlowProvider.notifier)
      ..selectMenu(seedMenus[0])
      ..selectStartAt(startAt)
      ..selectMenu(seedMenus[1]);

    expect(container.read(reservationFlowProvider).startAt, isNull);
  });

  test('予約が完了したあとにメニューを選ぶと、同じメニューでも新しい予約の流れになる', () {
    final container = ProviderContainer.test();
    container.read(reservationFlowProvider.notifier)
      ..selectMenu(seedMenus[0])
      ..selectStartAt(startAt)
      ..complete()
      ..selectMenu(seedMenus[0]);

    expect(
      container.read(reservationFlowProvider),
      ReservationDraft(menu: seedMenus[0]),
    );
  });
}
