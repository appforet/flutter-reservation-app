import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';

import '../../support/component_host.dart';

void main() {
  testWidgets('題名を真ん中に Zen Maru Gothic の 17px 太字で出し、戻るを押すと処理を呼ぶ', (
    tester,
  ) async {
    var backs = 0;
    await pumpComponent(
      tester,
      const SizedBox(),
      appBar: AppTopBar(title: 'ご予約', onBack: () => backs++),
    );

    final title = tester.widget<Text>(find.text('ご予約'));
    expect(title.style?.fontFamily, AppFonts.heading);
    expect(title.style?.fontSize, 17);
    expect(title.style?.fontWeight, FontWeight.w700);
    expect(title.style?.color, AppColors.ink);
    final bar = tester.getRect(find.byType(AppTopBar));
    expect(tester.getCenter(find.text('ご予約')).dx, bar.center.dx);

    final back = find.byKey(AppTopBarKeys.back);
    expect(
      tester.getSize(back),
      const Size.square(AppSizes.tapTarget),
    );
    expect(find.byTooltip('戻る'), findsOneWidget);
    await tester.tap(back);
    expect(backs, 1);
  });

  testWidgets('戻るの処理を渡さないと、戻るを出さず、題名は真ん中のまま', (tester) async {
    await pumpComponent(
      tester,
      const SizedBox(),
      appBar: const AppTopBar(title: 'マイページ'),
    );

    expect(find.byKey(AppTopBarKeys.back), findsNothing);
    final bar = tester.getRect(find.byType(AppTopBar));
    expect(tester.getCenter(find.text('マイページ')).dx, bar.center.dx);
  });

  testWidgets('題名の横に印（「管理者」）を、ink の地に白の 11px 太字で出せる。読み上げは題名に続けて読む', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpComponent(
      tester,
      const SizedBox(),
      appBar: const AppTopBar(title: 'メニュー管理', titleBadge: '管理者'),
    );

    final badge = find.byKey(AppTopBarKeys.titleBadge);
    final text = tester.widget<Text>(
      find.descendant(of: badge, matching: find.text('管理者')),
    );
    expect(text.style?.fontSize, 11);
    expect(text.style?.fontWeight, FontWeight.w700);
    expect(text.style?.color, AppColors.surface);
    final box = tester.widget<Container>(badge).decoration! as BoxDecoration;
    expect(box.color, AppColors.ink);
    expect(
      tester.getRect(badge).left - tester.getRect(find.text('メニュー管理')).right,
      AppSizes.topBarTitleBadgeGap,
    );
    // 題名と印のまとまりは、バーの真ん中に置く。
    final bar = tester.getRect(find.byType(AppTopBar));
    final group = tester
        .getRect(find.text('メニュー管理'))
        .expandToInclude(
          tester.getRect(badge),
        );
    expect(group.center.dx, closeTo(bar.center.dx, 0.5));
    expect(find.bySemanticsLabel('メニュー管理 管理者'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('右に部品を置ける', (tester) async {
    await pumpComponent(
      tester,
      const SizedBox(),
      appBar: AppTopBar(
        title: 'ホーム',
        trailing: IconButton(
          onPressed: () {},
          icon: const Icon(Icons.notifications_none),
        ),
      ),
    );

    expect(find.byIcon(Icons.notifications_none), findsOneWidget);
  });

  testWidgets('題名は見出しとして読む', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpComponent(
      tester,
      const SizedBox(),
      appBar: const AppTopBar(title: 'ご予約'),
    );

    expect(
      tester.getSemantics(find.text('ご予約')),
      matchesSemantics(label: 'ご予約', isHeader: true),
    );
    semantics.dispose();
  });

  testWidgets('文字の大きさ 2.0 でも、題名はバーからはみ出さない（1.34 倍までにする）', (tester) async {
    await pumpComponent(
      tester,
      const SizedBox(),
      appBar: AppTopBar(title: 'ご予約', onBack: () {}),
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
    final title = tester.widget<RichText>(
      find.descendant(of: find.text('ご予約'), matching: find.byType(RichText)),
    );
    expect(title.textScaler, const TextScaler.linear(1.34));
    expectTextFitsIn(tester, find.text('ご予約'), find.byType(AppTopBar));
  });
}
