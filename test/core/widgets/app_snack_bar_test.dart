import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';

const _messageKey = Key('test.message');

Future<BuildContext> _pump(WidgetTester tester) async {
  late BuildContext pageContext;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (context) {
            pageContext = context;
            return const SizedBox();
          },
        ),
      ),
    ),
  );
  return pageContext;
}

SnackBar _snackBar(WidgetTester tester) =>
    tester.widget<SnackBar>(find.byType(SnackBar));

AppIcon _icon(WidgetTester tester) => tester.widget<AppIcon>(
  find.descendant(of: find.byType(SnackBar), matching: find.byType(AppIcon)),
);

Text _text(WidgetTester tester) => tester.widget<Text>(
  find.descendant(of: find.byType(SnackBar), matching: find.byType(Text)),
);

void main() {
  testWidgets('成功は、ink の地と緑のチェック（T-02・T-03）', (tester) async {
    final context = await _pump(tester);

    showAppSnackBar(context, '保存しました', kind: AppToastKind.success);
    await tester.pumpAndSettle();

    expect(_snackBar(tester).backgroundColor, AppColors.ink);
    expect(_icon(tester).glyph, AppIconGlyph.check);
    expect(_icon(tester).color, AppColors.toastIcon);
    expect(_text(tester).style?.color, AppColors.surface);
  });

  testWidgets('お知らせ（「準備中です」）は、ink の地とベル', (tester) async {
    final context = await _pump(tester);

    showAppSnackBar(context, '準備中です', kind: AppToastKind.info);
    await tester.pumpAndSettle();

    expect(_snackBar(tester).backgroundColor, AppColors.ink);
    expect(_icon(tester).glyph, AppIconGlyph.bell);
    expect(_icon(tester).color, AppColors.toastIcon);
  });

  testWidgets('失敗は、danger の地と白の注意のアイコン（T-07）。「再試行」は置かない', (tester) async {
    final context = await _pump(tester);

    showAppSnackBar(context, '保存できませんでした', kind: AppToastKind.error);
    await tester.pumpAndSettle();

    expect(_snackBar(tester).backgroundColor, AppColors.danger);
    expect(_icon(tester).glyph, AppIconGlyph.info);
    expect(_icon(tester).color, AppColors.onp);
    expect(_text(tester).style?.color, AppColors.onp);
    expect(_snackBar(tester).action, isNull);
  });

  testWidgets('形は、浮いた形・角丸 14・高さ 52 以上・14px の太さ 500・約 3 秒', (tester) async {
    final context = await _pump(tester);

    showAppSnackBar(context, '保存しました', kind: AppToastKind.success);
    await tester.pumpAndSettle();

    final snackBar = _snackBar(tester);
    expect(snackBar.behavior, SnackBarBehavior.floating);
    expect(
      snackBar.shape,
      const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
    );
    expect(snackBar.duration, const Duration(seconds: 3));
    expect(
      tester.getSize(find.byType(AppToastContent)).height,
      greaterThanOrEqualTo(AppSizes.toastMinHeight),
    );
    final style = _text(tester).style!;
    expect(style.fontSize, 14);
    expect(style.fontWeight, FontWeight.w500);
    // アイコンが文字の左にある。
    expect(
      tester.getRect(find.byType(AppIcon)).right,
      lessThan(tester.getRect(find.text('保存しました')).left),
    );

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('前の通知が出ていれば消してから出し、文言の Text に Key を付けられる', (tester) async {
    final context = await _pump(tester);
    final messenger = ScaffoldMessenger.of(context);

    showAppSnackBarOn(messenger, '1 つ目', kind: AppToastKind.success);
    await tester.pumpAndSettle();
    showAppSnackBarOn(
      messenger,
      '2 つ目',
      kind: AppToastKind.error,
      messageKey: _messageKey,
    );
    await tester.pumpAndSettle();

    expect(find.text('1 つ目'), findsNothing);
    expect(tester.widget<Text>(find.byKey(_messageKey)).data, '2 つ目');
  });
}
