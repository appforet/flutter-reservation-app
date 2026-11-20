/// ガラス風のタブバーの、長押ししてなぞる動きの判定（#36）。描画から切り離した純粋な関数。
library;

import 'dart:ui';

/// タブバーの左端からの横の位置 [x] にあるタブの番号。
///
/// タブバーの幅 [width] を [count] 個のタブで等分する。境目はその右側のタブとし、
/// 左右の外は端のタブとする。
int tabIndexAt(double x, {required double width, required int count}) {
  return (x / (width / count)).floor().clamp(0, count - 1);
}

/// 長押ししてなぞったあと、タブバーの左上からの位置 [position] で指を離したときに
/// 移るタブの番号。
///
/// タブバー（大きさ [size]、縁を含む）の中で離したら、その位置のタブに移る。
/// 外で離したら、長押しを始めたタブ [startIndex] のままにする。
///
/// タブの並びは、タブバーの左右の縁から [inset] だけ内側にある（その幅を等分する）。
/// 縁の余白で離したときは、端のタブに移る。
int releasedTabIndex(
  Offset position, {
  required Size size,
  required int count,
  required int startIndex,
  double inset = 0,
}) {
  if (!isOnTabBar(position, size: size)) return startIndex;
  return tabIndexAt(
    position.dx - inset,
    width: size.width - inset * 2,
    count: count,
  );
}

/// タブバーの左上からの位置 [position] が、タブバー（大きさ [size]、縁を含む）の
/// 中にあるか。
bool isOnTabBar(Offset position, {required Size size}) =>
    position.dx >= 0 &&
    position.dy >= 0 &&
    position.dx <= size.width &&
    position.dy <= size.height;
