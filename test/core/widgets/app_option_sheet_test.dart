import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_option_sheet.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

// 選択肢を開く共通のボトムシート（#112 要件 3・テスト方針 7、技術的な決定 7）。

Key _optionKey(int? value) => ValueKey('test.option:$value');

final _options = <AppOptionSheetItem<int?>>[
  (value: null, label: '受け付けない', key: _optionKey(null)),
  (value: 1, label: '開始1時間前', key: _optionKey(1)),
  (value: 3, label: '開始3時間前', key: _optionKey(3)),
];

/// シートを開くボタンを出し、押してシートを開く。結果は [results] に入る
/// （閉じただけのときは `null`）。
Future<void> _open(
  WidgetTester tester, {
  required List<({int? value})?> results,
  int? selected = 3,
  double textScale = 1,
  Size size = const Size(390, 844),
  List<AppOptionSheetItem<int?>>? options,
}) async {
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('ja'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(
              await showAppOptionSheet<int?>(
                context,
                title: '当日予約の締切',
                options: options ?? _options,
                selected: selected,
              ),
            ),
            child: const Text('開く'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('開く'));
  await tester.pumpAndSettle();
}

/// [value] の行に、チェックの印があるか。
bool _isChecked(WidgetTester tester, int? value) => find
    .descendant(
      of: find.byKey(_optionKey(value)),
      matching: find.byKey(AppOptionSheetKeys.check),
    )
    .evaluate()
    .isNotEmpty;

void main() {
  testWidgets('題名（行の名前）と選択肢と「キャンセル」が出て、選んでいる行にだけ primary のチェックが付く', (
    tester,
  ) async {
    await _open(tester, results: []);

    expect(find.text('当日予約の締切'), findsOneWidget);
    for (final option in _options) {
      expect(find.byKey(option.key!), findsOneWidget);
    }
    expect(find.byKey(AppOptionSheetKeys.cancel), findsOneWidget);
    expect(_isChecked(tester, 3), isTrue);
    expect(_isChecked(tester, 1), isFalse);
    expect(_isChecked(tester, null), isFalse);
    final check = tester.widget<AppIcon>(
      find.byKey(AppOptionSheetKeys.check),
    );
    expect(check.color, AppColors.primary);
  });

  testWidgets('形はデザイン案のとおり（上の角丸 24、つまみ 40×5、題名 16、行の高さ 56 以上）', (
    tester,
  ) async {
    await _open(tester, results: []);

    expect(
      tester.getSize(find.byKey(AppOptionSheetKeys.handle)),
      const Size(AppSizes.sheetHandleWidth, AppSizes.sheetHandleHeight),
    );
    final title = tester.widget<Text>(find.text('当日予約の締切'));
    expect(title.style!.fontSize, AppSizes.sheetTitleFontSize);
    for (final option in _options) {
      expect(
        tester.getSize(find.byKey(option.key!)).height,
        greaterThanOrEqualTo(AppSizes.sheetOptionMinHeight),
      );
    }
    expect(AppSizes.sheetRadius, 24);
    expect(AppSizes.sheetOptionMinHeight, 56);
  });

  testWidgets('選択肢の行を押すと、その値を返して閉じる', (tester) async {
    final results = <({int? value})?>[];
    await _open(tester, results: results);

    await tester.tap(find.byKey(_optionKey(1)));
    await tester.pumpAndSettle();

    expect(results, [(value: 1)]);
    expect(find.byKey(AppOptionSheetKeys.sheet), findsNothing);
  });

  testWidgets('値が null の選択肢（受け付けない）も、閉じただけと見分けて返す', (tester) async {
    final results = <({int? value})?>[];
    await _open(tester, results: results);

    await tester.tap(find.byKey(_optionKey(null)));
    await tester.pumpAndSettle();

    expect(results, [(value: null)]);
  });

  testWidgets('「キャンセル」では、何も選ばずに閉じる', (tester) async {
    final results = <({int? value})?>[];
    await _open(tester, results: results);

    await tester.tap(find.byKey(AppOptionSheetKeys.cancel));
    await tester.pumpAndSettle();

    expect(results, [null]);
    expect(find.byKey(AppOptionSheetKeys.sheet), findsNothing);
  });

  testWidgets('シートの外を押すと、何も選ばずに閉じる', (tester) async {
    final results = <({int? value})?>[];
    await _open(tester, results: results);

    await tester.tapAt(const Offset(195, 40));
    await tester.pumpAndSettle();

    expect(results, [null]);
    expect(find.byKey(AppOptionSheetKeys.sheet), findsNothing);
  });

  testWidgets('端末の戻るでは、何も選ばずに閉じる', (tester) async {
    final results = <({int? value})?>[];
    await _open(tester, results: results);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(results, [null]);
    expect(find.byKey(AppOptionSheetKeys.sheet), findsNothing);
  });

  testWidgets('読み上げでは、選んでいる行を「選択中」として読む', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, results: []);

    expect(
      tester.getSemantics(find.byKey(_optionKey(3))),
      matchesSemantics(
        label: '開始3時間前',
        isButton: true,
        hasTapAction: true,
        isSelected: true,
        hasSelectedState: true,
        isEnabled: true,
        hasEnabledState: true,
      ),
    );
    expect(
      tester.getSemantics(find.byKey(_optionKey(1))),
      matchesSemantics(
        label: '開始1時間前',
        isButton: true,
        hasTapAction: true,
        hasSelectedState: true,
        isEnabled: true,
        hasEnabledState: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('文字の大きさ 2.0 でも、はみ出さずに「キャンセル」まで動かして押せる', (tester) async {
    final results = <({int? value})?>[];
    // 選択肢が多いとき（予約を受け付ける期間などより多い 6 つ）でも、画面に収まる。
    await _open(
      tester,
      results: results,
      textScale: 2,
      size: const Size(390, 640),
      options: [
        for (final hours in [null, 1, 2, 3, 6, 12])
          (
            value: hours,
            label: hours == null ? '受け付けない' : '開始$hours時間前',
            key: _optionKey(hours),
          ),
      ],
    );

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(AppOptionSheetKeys.cancel));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppOptionSheetKeys.cancel));
    await tester.pumpAndSettle();

    expect(results, [null]);
  });
}
