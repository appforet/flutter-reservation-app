import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/auth/presentation/welcome_page.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

import '../support/app_harness.dart';

Finder get _page => find.descendant(
  of: find.byType(WelcomePage),
  matching: find.byType(Scaffold),
);

void main() {
  testWidgets('広い画面では、表示の幅が 480px で中央に寄る', (tester) async {
    await AppHarness.pump(tester, size: const Size(1280, 800));

    final rect = tester.getRect(_page);
    expect(rect.width, 480);
    expect(rect.center.dx, 640);
  });

  testWidgets('広い画面では、枠の中の画面の大きさを 480px の枠の大きさとして伝える', (
    tester,
  ) async {
    await AppHarness.pump(tester, size: const Size(1280, 800));

    final context = tester.element(_page);
    expect(MediaQuery.sizeOf(context), const Size(480, 800));
    expect(MediaQuery.orientationOf(context), Orientation.portrait);
  });

  testWidgets('スマホの幅では、画面の幅いっぱいに表示する', (tester) async {
    await AppHarness.pump(tester);

    expect(tester.getRect(_page).width, 390);
  });

  testWidgets('画面の文言を ARB から生成したクラス経由で表示する', (tester) async {
    await AppHarness.pump(tester);

    final l10n = AppLocalizations.of(tester.element(_page));
    expect(find.text(l10n.welcomeLead), findsOneWidget);
    expect(find.text(l10n.welcomeShopLink), findsOneWidget);
  });

  testWidgets('Material の部品の文言が日本語になる', (tester) async {
    await AppHarness.pump(tester);

    final context = tester.element(_page);
    expect(Localizations.localeOf(context), const Locale('ja'));
    expect(MaterialLocalizations.of(context).backButtonTooltip, '戻る');
  });
}
