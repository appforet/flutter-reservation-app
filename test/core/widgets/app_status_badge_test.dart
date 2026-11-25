import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/widgets/app_status_badge.dart';

import '../../support/component_host.dart';

void main() {
  for (final (tone, label, background, foreground, border) in [
    (AppBadgeTone.positive, '予約確定', AppColors.soft, AppColors.pd, null),
    (
      AppBadgeTone.neutral,
      '来店済み',
      AppColors.bg,
      AppColors.sub,
      Border.all(color: AppColors.line),
    ),
    (
      AppBadgeTone.attention,
      '初回',
      AppColors.accentSoft,
      AppColors.accent,
      null,
    ),
  ]) {
    testWidgets('${tone.name} は、デザイン案の「$label」の色・角丸 8・12px 太字', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        Align(
          alignment: Alignment.centerLeft,
          child: AppStatusBadge(label: label, tone: tone),
        ),
      );

      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(AppStatusBadge),
          matching: find.byType(Container),
        ),
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, background);
      expect(decoration.border, border);
      expect(
        decoration.borderRadius,
        const BorderRadius.all(Radius.circular(8)),
      );
      expect(
        container.padding,
        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      );
      final text = tester.widget<Text>(find.text(label));
      expect(text.style?.color, foreground);
      expect(text.style?.fontSize, 12);
      expect(text.style?.fontWeight, FontWeight.w700);
    });
  }
}
