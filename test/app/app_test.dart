import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

Future<void> _pumpApp(WidgetTester tester, {required Size size}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const ProviderScope(child: App()));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('広い画面では、表示の幅が 480px で中央に寄る', (tester) async {
    await _pumpApp(tester, size: const Size(1280, 800));

    final rect = tester.getRect(find.byType(Scaffold));
    expect(rect.width, 480);
    expect(rect.center.dx, 640);
  });

  testWidgets('広い画面では、枠の中の画面の大きさを 480px の枠の大きさとして伝える', (
    tester,
  ) async {
    await _pumpApp(tester, size: const Size(1280, 800));

    final context = tester.element(find.byType(Scaffold));
    expect(MediaQuery.sizeOf(context), const Size(480, 800));
    expect(MediaQuery.orientationOf(context), Orientation.portrait);
  });

  testWidgets('スマホの幅では、画面の幅いっぱいに表示する', (tester) async {
    await _pumpApp(tester, size: const Size(390, 844));

    expect(tester.getRect(find.byType(Scaffold)).width, 390);
  });

  testWidgets('画面の文言を ARB から生成したクラス経由で表示する', (tester) async {
    await _pumpApp(tester, size: const Size(390, 844));

    final context = tester.element(find.byType(Scaffold));
    final l10n = AppLocalizations.of(context);
    expect(find.text(l10n.appTitle), findsOneWidget);
    expect(find.text(l10n.placeholderMessage), findsOneWidget);
  });

  testWidgets('Material の部品の文言が日本語になる', (tester) async {
    await _pumpApp(tester, size: const Size(390, 844));

    final context = tester.element(find.byType(Scaffold));
    expect(Localizations.localeOf(context), const Locale('ja'));
    expect(MaterialLocalizations.of(context).backButtonTooltip, '戻る');
  });
}
