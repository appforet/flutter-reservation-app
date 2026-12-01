import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';

import 'golden_support.dart';

/// [family] のフォントで「111」を 20 の大きさで描いたときの幅。
///
/// テストの既定のフォントは、どの文字も幅が文字の大きさと同じ（四角）なので 60 になる。
Future<double> _widthOf(WidgetTester tester, String family) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        // フォントを読み込んだあとに描き直されるように、毎回別の Key にする。
        child: Text(
          '111',
          key: UniqueKey(),
          style: TextStyle(fontFamily: family, fontSize: 20),
        ),
      ),
    ),
  );
  return tester.getSize(find.text('111')).width;
}

void main() {
  test('読み込むフォントは、pubspec の fonts と同じ family・ファイルである', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json'))
            as List<dynamic>;
    final bundled = {
      for (final family in manifest.cast<Map<String, dynamic>>())
        if (family['family'] case AppFonts.heading || AppFonts.body)
          family['family'] as String: [
            for (final font
                in (family['fonts'] as List<dynamic>)
                    .cast<Map<String, dynamic>>())
              (font['asset'] as String).replaceFirst('assets/fonts/', ''),
          ],
    };

    expect(bundledFontFiles, bundled);
  });

  testWidgets('読み込むと、文字が四角ではなく同梱のフォントで描かれる', (tester) async {
    for (final family in [AppFonts.heading, AppFonts.body]) {
      expect(await _widthOf(tester, family), 60, reason: '読み込む前の $family');
    }

    await tester.runAsync(loadBundledFonts);

    for (final family in [AppFonts.heading, AppFonts.body]) {
      final width = await _widthOf(tester, family);
      expect(width, greaterThan(0), reason: family);
      expect(width, lessThan(60), reason: '読み込んだあとの $family');
    }
  });

  testWidgets('expectNothingScrolledOut は、縦にはみ出していると失敗する', (tester) async {
    Future<void> pumpList(double height) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ListView(children: [SizedBox(height: height)]),
      ),
    );

    await pumpList(100);
    expectNothingScrolledOut(tester);

    await pumpList(5000);
    expect(
      () => expectNothingScrolledOut(tester),
      throwsA(isA<TestFailure>()),
    );
  });

  testWidgets('describeVerticalScrollContents は、画面に余りがあっても、下の余白の違いが出る', (
    tester,
  ) async {
    Future<String> describe(Widget scrollView) async {
      await tester.pumpWidget(
        Directionality(textDirection: TextDirection.ltr, child: scrollView),
      );
      return describeVerticalScrollContents(tester);
    }

    Widget list(double bottom) => ListView(
      padding: EdgeInsets.only(top: 8, bottom: bottom),
      children: const [SizedBox(height: 100)],
    );
    Widget single(double bottom) => SingleChildScrollView(
      padding: EdgeInsets.only(top: 8, bottom: bottom),
      child: const SizedBox(height: 100),
    );

    expect(await describe(list(32)), 'Scrollable 140.00\n');
    expect(await describe(list(40)), 'Scrollable 148.00\n');
    expect(await describe(single(32)), 'Scrollable 140.00\n');
    expect(await describe(single(40)), 'Scrollable 148.00\n');
    // 横のスクロールは数えない。
    expect(
      await describe(
        const SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: 100, height: 100),
        ),
      ),
      '\n',
    );
  });

  testWidgets(
    'describeVerticalScrollContents は、複数行の入力欄の中のスクロールを数えない',
    (tester) async {
      Future<String> describe({required int? maxLines}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 40),
                child: Column(
                  children: [
                    const SizedBox(height: 100),
                    TextField(minLines: 3, maxLines: maxLines),
                  ],
                ),
              ),
            ),
          ),
        );
        return describeVerticalScrollContents(tester);
      }

      // 入力欄の中のスクロールにはビューポートがないので、数えると失敗していた。
      final multiLine = await describe(maxLines: null);
      final fixedLines = await describe(maxLines: 5);
      expect(multiLine, matches(RegExp(r'^Scrollable [0-9.]+\n$')));
      expect(fixedLines, matches(RegExp(r'^Scrollable [0-9.]+\n$')));
    },
  );

  testWidgets('expectNothingScrolledOut は、入力欄の中で文字がスクロールしていても失敗しない', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              TextField(
                maxLines: 2,
                controller: TextEditingController(
                  text: List.filled(10, '行').join('\n'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expectNothingScrolledOut(tester);
  });
}
