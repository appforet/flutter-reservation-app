import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';

import '../../support/component_host.dart';

ButtonStyle _styleOf(WidgetTester tester, Finder button) =>
    tester.widget<ButtonStyleButton>(button).style!;

void main() {
  group('主ボタン', () {
    testWidgets('デザイン案の寸法と色で、横幅いっぱいに出て、押すと処理を呼ぶ', (tester) async {
      var taps = 0;
      await pumpComponent(
        tester,
        AppPrimaryButton(label: '予約する', onPressed: () => taps++),
      );

      final button = find.byType(FilledButton);
      expect(tester.getSize(button), const Size(358, 54));
      final style = _styleOf(tester, button);
      expect(style.backgroundColor?.resolve({}), AppColors.primary);
      expect(style.foregroundColor?.resolve({}), AppColors.onp);
      expect(
        style.shape?.resolve({}),
        const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
        ),
      );
      final text = style.textStyle!.resolve({})!;
      expect(text.fontSize, 16);
      expect(text.fontWeight, FontWeight.w700);

      await tester.tap(find.text('予約する'));
      expect(taps, 1);
    });

    testWidgets('処理を渡さないと押せない', (tester) async {
      await pumpComponent(
        tester,
        const AppPrimaryButton(label: '予約する', onPressed: null),
      );

      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).enabled,
        isFalse,
      );
    });

    testWidgets('処理中は押せず、アイコンの場所に進行表示を出す', (tester) async {
      var taps = 0;
      const busyKey = Key('busy');
      await pumpComponent(
        tester,
        AppPrimaryButton(
          label: '保存する',
          busy: true,
          busyKey: busyKey,
          onPressed: () => taps++,
        ),
      );

      expect(find.byKey(busyKey), findsOneWidget);
      expect(find.text('保存する'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).enabled,
        isFalse,
      );
      expect(tester.getSize(find.byType(FilledButton)).height, 54);
      await tester.tap(find.byType(FilledButton), warnIfMissed: false);
      expect(taps, 0);
    });

    testWidgets('アイコンを文字の前に出せる', (tester) async {
      await pumpComponent(
        tester,
        AppPrimaryButton(
          label: '電話する',
          glyph: AppIconGlyph.phone,
          onPressed: () {},
        ),
      );

      final icon = find.byWidgetPredicate(
        (widget) => widget is AppIcon && widget.glyph == AppIconGlyph.phone,
      );
      expect(icon, findsOneWidget);
      expect(tester.getSize(icon), const Size.square(AppSizes.buttonIconSize));
    });

    testWidgets('押せないときは、アイコンがボタンの文字と同じ色になる', (tester) async {
      await pumpComponent(
        tester,
        const AppPrimaryButton(
          label: 'メニューを登録',
          glyph: AppIconGlyph.plus,
          onPressed: null,
        ),
      );
      await tester.pumpAndSettle();

      final textColor = DefaultTextStyle.of(
        tester.element(find.text('メニューを登録')),
      ).style.color;
      expect(textColor, isNot(AppColors.onp));
      // IconTheme を読み返すのではなく、AppIcon が実際に描く線の色を確かめる。
      expect(
        tester.renderObject(
          find.descendant(
            of: find.byType(AppIcon),
            matching: find.byType(CustomPaint),
          ),
        ),
        paints..path(color: textColor),
      );
    });

    testWidgets('文字の大きさ 2.0 で、長い文言でも、ボタンが伸びてはみ出さない', (tester) async {
      await pumpComponent(
        tester,
        AppPrimaryButton(label: 'お客さんとして試す（登録せずに入る）', onPressed: () {}),
        textScale: 2,
        width: 240,
      );

      expect(tester.takeException(), isNull);
      final button = find.byType(FilledButton);
      expect(
        tester.getSize(button).height,
        greaterThan(AppSizes.primaryButtonHeight),
      );
      expectTextFitsIn(tester, find.text('お客さんとして試す（登録せずに入る）'), button);
    });
  });

  group('枠線のボタン', () {
    testWidgets('処理中は押せず、アイコンの代わりに進行表示を出す', (tester) async {
      var taps = 0;
      const busyKey = Key('busy');
      await pumpComponent(
        tester,
        AppOutlinedButton(
          label: '休業日を追加',
          glyph: AppIconGlyph.plus,
          busy: true,
          busyKey: busyKey,
          onPressed: () => taps++,
        ),
      );

      expect(find.byKey(busyKey), findsOneWidget);
      expect(find.byType(AppIcon), findsNothing);
      expect(find.text('休業日を追加'), findsOneWidget);
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).enabled,
        isFalse,
      );
      await tester.tap(find.byType(OutlinedButton), warnIfMissed: false);
      expect(taps, 0);
    });

    testWidgets('メインの色の枠線（1.5）と濃い緑の 16px 太字で、高さ 52', (tester) async {
      var taps = 0;
      await pumpComponent(
        tester,
        AppOutlinedButton(label: '電話する', onPressed: () => taps++),
      );

      final button = find.byType(OutlinedButton);
      expect(tester.getSize(button), const Size(358, 52));
      final style = _styleOf(tester, button);
      expect(
        style.side?.resolve({}),
        const BorderSide(color: AppColors.primary, width: 1.5),
      );
      expect(style.foregroundColor?.resolve({}), AppColors.pd);
      expect(style.backgroundColor?.resolve({}), AppColors.surface);
      expect(style.textStyle!.resolve({})!.fontSize, 16);
      expect(style.textStyle!.resolve({})!.fontWeight, FontWeight.w700);

      await tester.tap(find.text('電話する'));
      expect(taps, 1);
    });

    testWidgets('控えめな種類は、line の枠線（1）と本文の色の 15px', (tester) async {
      await pumpComponent(
        tester,
        AppOutlinedButton(
          label: '登録せずにお店を見る',
          tone: AppOutlinedButtonTone.neutral,
          onPressed: () {},
        ),
      );

      final style = _styleOf(tester, find.byType(OutlinedButton));
      expect(
        style.side?.resolve({}),
        const BorderSide(color: AppColors.line),
      );
      expect(style.foregroundColor?.resolve({}), AppColors.ink);
      expect(style.textStyle!.resolve({})!.fontSize, 15);
      expect(style.textStyle!.resolve({})!.fontWeight, FontWeight.w500);
    });

    testWidgets('文字の大きさ 2.0 で、長い文言でも、ボタンが伸びてはみ出さない', (tester) async {
      await pumpComponent(
        tester,
        AppOutlinedButton(label: '登録せずにお店の情報を見る', onPressed: () {}),
        textScale: 2,
        width: 240,
      );

      expect(tester.takeException(), isNull);
      final button = find.byType(OutlinedButton);
      expect(
        tester.getSize(button).height,
        greaterThan(AppSizes.outlinedButtonHeight),
      );
      expectTextFitsIn(tester, find.text('登録せずにお店の情報を見る'), button);
    });
  });
}
