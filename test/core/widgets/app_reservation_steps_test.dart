import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_reservation_steps.dart';

import '../../support/component_host.dart';

/// 手順の丸（28×28 の Container）の地の色。
Color? _circleColor(WidgetTester tester, ReservationStep step) {
  final circle = tester.widget<Container>(
    find
        .descendant(
          of: find.byKey(AppReservationStepsKeys.step(step)),
          matching: find.byType(Container),
        )
        .first,
  );
  return (circle.decoration! as BoxDecoration).color;
}

Color? _connectorColor(WidgetTester tester, ReservationStep step) {
  final connector = tester.widget<Container>(
    find.byKey(AppReservationStepsKeys.connector(step)),
  );
  return (connector.decoration! as BoxDecoration).color;
}

Color? _labelColor(WidgetTester tester, String label) =>
    tester.widget<Text>(find.text(label)).style?.color;

final Finder _checkIcon = find.byWidgetPredicate(
  (widget) => widget is AppIcon && widget.glyph == AppIconGlyph.check,
);

void main() {
  testWidgets('1 メニュー: 今の手順だけメインの色で、ほかは枠線の丸', (tester) async {
    await pumpComponent(
      tester,
      const AppReservationSteps(current: ReservationStep.menu),
    );

    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(_circleColor(tester, ReservationStep.menu), AppColors.primary);
    expect(_circleColor(tester, ReservationStep.datetime), AppColors.surface);
    expect(_circleColor(tester, ReservationStep.confirm), AppColors.surface);
    expect(_labelColor(tester, 'メニュー'), AppColors.pd);
    expect(_labelColor(tester, '日時'), AppColors.sub);
    expect(_labelColor(tester, '確認'), AppColors.sub);
    expect(_connectorColor(tester, ReservationStep.datetime), AppColors.line);
    expect(_connectorColor(tester, ReservationStep.confirm), AppColors.line);
  });

  testWidgets('2 日時: 済んだメニューはチェックになり、その後ろの線がメインの色', (tester) async {
    await pumpComponent(
      tester,
      const AppReservationSteps(current: ReservationStep.datetime),
    );

    expect(find.text('1'), findsNothing);
    expect(_checkIcon, findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(_circleColor(tester, ReservationStep.datetime), AppColors.primary);
    expect(_labelColor(tester, '日時'), AppColors.pd);
    expect(_labelColor(tester, '確認'), AppColors.sub);
    expect(
      _connectorColor(tester, ReservationStep.datetime),
      AppColors.primary,
    );
    expect(_connectorColor(tester, ReservationStep.confirm), AppColors.line);
  });

  testWidgets('3 確認: すべての線がメインの色', (tester) async {
    await pumpComponent(
      tester,
      const AppReservationSteps(current: ReservationStep.confirm),
    );

    expect(_checkIcon, findsNWidgets(2));
    expect(find.text('3'), findsOneWidget);
    expect(_labelColor(tester, '確認'), AppColors.pd);
    expect(
      _connectorColor(tester, ReservationStep.confirm),
      AppColors.primary,
    );
  });

  testWidgets('読み上げでは、手順の表示の名前・今の手順・済んだ手順が分かる', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpComponent(
      tester,
      const AppReservationSteps(current: ReservationStep.datetime),
    );

    expect(find.bySemanticsLabel('予約の手順'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('済み')), findsOneWidget);
    expect(
      tester.getSemantics(
        find.byKey(
          AppReservationStepsKeys.step(
            ReservationStep.datetime,
          ),
        ),
      ),
      isSemantics(isSelected: true),
    );
    semantics.dispose();
  });

  testWidgets('文字の大きさ 2.0 でも、はみ出さない', (tester) async {
    await pumpComponent(
      tester,
      const AppReservationSteps(current: ReservationStep.datetime),
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
  });
}
