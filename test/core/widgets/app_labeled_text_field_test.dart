import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_labeled_text_field.dart';

import '../../support/component_host.dart';

const _fieldKey = Key('test.field');

void main() {
  testWidgets('ラベル・必須の印・補足の文を出し、入力を受け取る', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await pumpComponent(
      tester,
      AppLabeledTextField(
        label: '電話番号',
        fieldKey: _fieldKey,
        controller: controller,
        isRequired: true,
        hintText: '090-1234-5678',
        helperText: '当日の急な連絡にのみ使用します',
      ),
    );

    expect(find.text('電話番号'), findsOneWidget);
    expect(find.text('必須'), findsOneWidget);
    expect(find.text('当日の急な連絡にのみ使用します'), findsOneWidget);
    expect(find.text('090-1234-5678'), findsOneWidget);

    final mark = tester.widget<Container>(
      find.byKey(AppLabeledTextFieldKeys.requiredMark),
    );
    expect(
      (mark.decoration! as BoxDecoration).color,
      AppColors.accentSoft,
    );
    final markText = tester.widget<Text>(find.text('必須'));
    expect(markText.style?.color, AppColors.accentText);
    expect(markText.style?.fontSize, 11);

    await tester.enterText(find.byKey(_fieldKey), '0312345678');
    expect(controller.text, '0312345678');
  });

  testWidgets('必須でなければ印を出さない。補足の文がなければ出さない', (tester) async {
    await pumpComponent(
      tester,
      const AppLabeledTextField(label: 'メールアドレス', fieldKey: _fieldKey),
    );

    expect(find.byKey(AppLabeledTextFieldKeys.requiredMark), findsNothing);
    expect(find.text('必須'), findsNothing);
  });

  testWidgets('入力欄は高さ 52・角丸 12・line の枠線・白の地', (tester) async {
    await pumpComponent(
      tester,
      const AppLabeledTextField(label: 'メールアドレス', fieldKey: _fieldKey),
    );

    final decorator = find.descendant(
      of: find.byKey(_fieldKey),
      matching: find.byType(InputDecorator),
    );
    expect(tester.getSize(decorator).height, AppSizes.inputHeight);
    final decoration = tester.widget<InputDecorator>(decorator).decoration;
    expect(decoration.fillColor, AppColors.surface);
    expect(
      decoration.enabledBorder,
      const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: AppColors.line),
      ),
    );
    expect(
      decoration.contentPadding,
      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    );
  });

  testWidgets('読み上げでは、ラベルと必須を入力欄の名前として読む', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpComponent(
      tester,
      const AppLabeledTextField(
        label: '電話番号',
        fieldKey: _fieldKey,
        isRequired: true,
      ),
    );

    expect(
      tester.getSemantics(find.byKey(_fieldKey)),
      isSemantics(label: '電話番号 必須', isTextField: true),
    );
    semantics.dispose();
  });

  testWidgets('文字の大きさ 2.0 で、入力欄が伸びて、ラベル・入力・補足の文がはみ出さない', (tester) async {
    await pumpComponent(
      tester,
      const AppLabeledTextField(
        label: 'メールアドレス（ログインに使います）',
        fieldKey: _fieldKey,
        isRequired: true,
        hintText: 'example@mail.com',
        helperText: 'ご予約の確認のお知らせをお送りします',
      ),
      textScale: 2,
      width: 240,
    );
    await tester.enterText(find.byKey(_fieldKey), 'taro@example.com');
    await tester.pump();

    expect(tester.takeException(), isNull);
    final decorator = find.descendant(
      of: find.byKey(_fieldKey),
      matching: find.byType(InputDecorator),
    );
    expect(
      tester.getSize(decorator).height,
      greaterThan(AppSizes.inputHeight),
    );
    final editable = find.descendant(
      of: find.byKey(_fieldKey),
      matching: find.byType(EditableText),
    );
    final editableRect = tester.getRect(editable);
    final decoratorRect = tester.getRect(decorator);
    expect(
      decoratorRect.top <= editableRect.top &&
          editableRect.bottom <= decoratorRect.bottom,
      isTrue,
      reason: '入力 $editableRect が入力欄 $decoratorRect からはみ出している',
    );
    final field = find.byType(AppLabeledTextField);
    expectTextFitsIn(tester, find.text('メールアドレス（ログインに使います）'), field);
    expectTextFitsIn(tester, find.text('ご予約の確認のお知らせをお送りします'), field);
  });

  for (final textScale in [1.0, 2.0]) {
    testWidgets(
      'キーボードが出て入力欄が見えるところまで動くときも、上のラベルが隠れない余白を取る（文字の大きさ $textScale）',
      (tester) async {
        await pumpComponent(
          tester,
          const AppLabeledTextField(label: 'セイ', isRequired: true),
          textScale: textScale,
        );

        final field = tester.widget<TextField>(find.byType(TextField));
        final labelTop = tester.getTopLeft(find.byType(AppLabeledTextField)).dy;
        final fieldTop = tester.getTopLeft(find.byType(TextField)).dy;
        // 入力欄の上の余白（20）に、ラベルの行と入力欄との間隔を足した分を取る。
        expect(
          field.scrollPadding.top,
          greaterThanOrEqualTo(fieldTop - labelTop + 20),
        );
      },
    );
  }
}
