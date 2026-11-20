import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/widgets/glass_tab_drag.dart';

void main() {
  group('tabIndexAt（指の横の位置からタブの番号を求める）', () {
    test('幅 300 に 3 つのタブがあるとき、各タブの中ほどはそのタブになる', () {
      expect(tabIndexAt(50, width: 300, count: 3), 0);
      expect(tabIndexAt(150, width: 300, count: 3), 1);
      expect(tabIndexAt(250, width: 300, count: 3), 2);
    });

    test('タブの境目は、右側のタブになる', () {
      expect(tabIndexAt(99.9, width: 300, count: 3), 0);
      expect(tabIndexAt(100, width: 300, count: 3), 1);
      expect(tabIndexAt(199.9, width: 300, count: 3), 1);
      expect(tabIndexAt(200, width: 300, count: 3), 2);
    });

    test('両端（右端ちょうどと、左右の外）は、端のタブになる', () {
      expect(tabIndexAt(0, width: 300, count: 3), 0);
      expect(tabIndexAt(-20, width: 300, count: 3), 0);
      expect(tabIndexAt(300, width: 300, count: 3), 2);
      expect(tabIndexAt(340, width: 300, count: 3), 2);
    });
  });

  group('releasedTabIndex（指を離した位置から、移るタブを求める）', () {
    const size = Size(300, 64);

    test('タブバーの中で離したら、離した位置のタブになる', () {
      expect(
        releasedTabIndex(
          const Offset(250, 32),
          size: size,
          count: 3,
          startIndex: 0,
        ),
        2,
      );
    });

    test('タブバーの外（上・下・左・右）で離したら、なぞり始める前のタブのまま', () {
      for (final outside in const [
        Offset(250, -1),
        Offset(250, 65),
        Offset(-1, 32),
        Offset(301, 32),
      ]) {
        expect(
          releasedTabIndex(outside, size: size, count: 3, startIndex: 1),
          1,
          reason: '$outside',
        );
      }
    });

    test('タブの並びが縁から内側にあるときは、内側の幅を等分してタブを求め、縁の余白で離してもタブバーの中とする', () {
      // 幅 308 の板の内側 4 に、幅 300 のタブの並びがある。
      const bar = Size(308, 72);
      int released(Offset position) => releasedTabIndex(
        position,
        size: bar,
        count: 3,
        startIndex: 1,
        inset: 4,
      );
      expect(released(const Offset(103.9, 36)), 0);
      expect(released(const Offset(104, 36)), 1);
      expect(released(const Offset(2, 36)), 0, reason: '左の縁の余白');
      expect(released(const Offset(306, 2)), 2, reason: '右上の縁の余白');
      expect(released(const Offset(309, 36)), 1, reason: '外');
    });

    test('タブバーの縁ちょうどは、タブバーの中とする', () {
      expect(
        releasedTabIndex(Offset.zero, size: size, count: 3, startIndex: 2),
        0,
      );
      expect(
        releasedTabIndex(
          const Offset(300, 64),
          size: size,
          count: 3,
          startIndex: 0,
        ),
        2,
      );
    });
  });
}
