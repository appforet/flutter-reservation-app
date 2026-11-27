import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/home/domain/last_reception.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';

Menu _menu(String id, int minutes) => Menu(
  id: id,
  name: id,
  durationMinutes: minutes,
  priceYen: 1000,
  isPublished: true,
);

void main() {
  test('いちばん短いメニューの所要時間が、終了の何分前かになる', () {
    expect(
      lastReceptionMinutesBeforeClose(
        [_menu('a', 90), _menu('b', 30), _menu('c', 60)],
        slotIntervalMinutes: 30,
      ),
      30,
    );
  });

  test('いちばん短いメニューが 60 分なら、60 分前', () {
    expect(
      lastReceptionMinutesBeforeClose(
        [_menu('a', 120), _menu('b', 60)],
        slotIntervalMinutes: 30,
      ),
      60,
    );
  });

  test('公開中のメニューがないときは null（注記を出さない）', () {
    expect(
      lastReceptionMinutesBeforeClose(const [], slotIntervalMinutes: 30),
      isNull,
    );
  });

  test('予約枠の間隔が 60 分のときは null（曜日ごとに違うことがあるので、注記を出さない）', () {
    expect(
      lastReceptionMinutesBeforeClose(
        [_menu('a', 30), _menu('b', 60)],
        slotIntervalMinutes: 60,
      ),
      isNull,
    );
  });

  test('予約枠の間隔が占有の記録の 30 分を割り切るなら（15 分）、30 分のときと同じ', () {
    expect(
      lastReceptionMinutesBeforeClose(
        [_menu('a', 60), _menu('b', 30)],
        slotIntervalMinutes: 15,
      ),
      30,
    );
  });
}
