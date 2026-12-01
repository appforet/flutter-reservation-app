import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_section_header.dart';

import '../../support/component_host.dart';

const _linkKey = Key('test.sectionLink');

final Finder _chevron = find.byWidgetPredicate(
  (widget) => widget is AppIcon && widget.glyph == AppIconGlyph.chevronRight,
);

void main() {
  testWidgets('見出しは Zen Maru Gothic の 18px 太字で、見出しとして読む', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpComponent(tester, const AppSectionHeader(title: 'ご予約中'));

    final title = tester.widget<Text>(find.text('ご予約中'));
    expect(title.style?.fontFamily, AppFonts.heading);
    expect(title.style?.fontSize, 18);
    expect(title.style?.fontWeight, FontWeight.w700);
    expect(
      tester.getSemantics(find.text('ご予約中')),
      matchesSemantics(label: 'ご予約中', isHeader: true),
    );
    semantics.dispose();
  });

  testWidgets('リンクがないときは、見出しだけを出す', (tester) async {
    await pumpComponent(tester, const AppSectionHeader(title: '予約履歴'));

    expect(find.byType(InkWell), findsNothing);
    expect(_chevron, findsNothing);
  });

  testWidgets('「すべて見る」のリンクは濃い緑の 13px で、44 以上の高さがあり、押せる', (
    tester,
  ) async {
    var taps = 0;
    await pumpComponent(
      tester,
      AppSectionHeader(
        title: 'メニュー',
        linkLabel: 'すべて見る',
        linkKey: _linkKey,
        onLinkTap: () => taps++,
      ),
    );

    final link = tester.widget<Text>(find.text('すべて見る'));
    expect(link.style?.color, AppColors.pd);
    expect(link.style?.fontSize, 13);
    expect(_chevron, findsOneWidget);
    final size = tester.getSize(find.byKey(_linkKey));
    expect(size.height, greaterThanOrEqualTo(AppSizes.tapTarget));
    expect(size.width, greaterThanOrEqualTo(AppSizes.tapTarget));

    await tester.tap(find.byKey(_linkKey));
    expect(taps, 1);
  });
}
