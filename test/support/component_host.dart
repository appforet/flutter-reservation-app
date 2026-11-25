import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 共通の部品（`lib/core/widgets/`）を、アプリと同じテーマ・日本語で 1 つだけ出す。
///
/// [textScale] で文字の大きさの設定を、[width] で部品の置き場の幅を変えられる。
Future<void> pumpComponent(
  WidgetTester tester,
  Widget child, {
  double textScale = 1,
  double width = 358,
  PreferredSizeWidget? appBar,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('ja'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: Scaffold(
          appBar: appBar,
          body: SingleChildScrollView(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: width, child: child),
            ),
          ),
        ),
      ),
    ),
  );
}

/// [text] の文字が、[container] の内側に収まっていて、行の数の上限で切れていないことを確かめる。
void expectTextFitsIn(WidgetTester tester, Finder text, Finder container) {
  final textRect = tester.getRect(text);
  final containerRect = tester.getRect(container);
  expect(
    containerRect.contains(textRect.topLeft) &&
        containerRect.contains(textRect.bottomRight - const Offset(0.1, 0.1)),
    isTrue,
    reason: '文字 $textRect が部品 $containerRect からはみ出している',
  );
  final paragraph = tester.renderObject<RenderParagraph>(text);
  expect(paragraph.didExceedMaxLines, isFalse, reason: '文字が切れている');
}
