import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/staff_home_sizes.dart';

/// 管理者のホームの寸法が、デザイン案の inline style の値と同じか（テスト方針 4）。
///
/// デザイン案: docs/design/AdminDashboard.dc.html
void main() {
  test('管理者のホームの寸法が、デザイン案（AdminDashboard）の値と同じ', () {
    // 本文 `padding:8px 16px 32px;gap:24px`、section `gap:12px`
    expect(
      StaffHomeSizes.bodyPadding,
      const EdgeInsets.fromLTRB(16, 8, 16, 32),
    );
    expect(StaffHomeSizes.sectionGap, 24);
    expect(StaffHomeSizes.sectionContentGap, 12);
    // 「本日」13px、日付 22px、`gap:2px`
    expect(StaffHomeSizes.dateLabelFontSize, 13);
    expect(StaffHomeSizes.dateFontSize, 22);
    expect(StaffHomeSizes.dateGap, 2);
    // 数の欄 `gap:8px`、`padding:14px 12px;gap:6px`、見出し 12px・数 28px・単位 13px・
    // 数と単位 `gap:2px`
    expect(StaffHomeSizes.statGap, 8);
    expect(
      StaffHomeSizes.statPadding,
      const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    );
    expect(StaffHomeSizes.statInnerGap, 6);
    expect(StaffHomeSizes.statLabelFontSize, 12);
    expect(StaffHomeSizes.statValueFontSize, 28);
    expect(StaffHomeSizes.statUnitFontSize, 13);
    expect(StaffHomeSizes.statUnitGap, 2);
    // 管理メニュー `gap:10px`、ボタン `padding:16px;min-height:96px;gap:10px`、
    // アイコンの地 40×40・角丸 12、アイコン 22、文字 14px
    expect(StaffHomeSizes.menuGap, 10);
    expect(StaffHomeSizes.menuPadding, 16);
    expect(StaffHomeSizes.menuMinHeight, 96);
    expect(StaffHomeSizes.menuInnerGap, 10);
    expect(StaffHomeSizes.menuIconBoxSize, 40);
    expect(StaffHomeSizes.menuIconBoxRadius, 12);
    expect(StaffHomeSizes.menuIconSize, 22);
    expect(StaffHomeSizes.menuFontSize, 14);
  });
}
