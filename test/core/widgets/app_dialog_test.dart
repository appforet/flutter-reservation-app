import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/layout/mobile_width_frame.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

const _confirmKey = Key('test.confirm');
const _cancelKey = Key('test.cancel');

AppDialog _dialog({
  AppDialogTone tone = AppDialogTone.danger,
  AppIconGlyph? icon = AppIconGlyph.calendar,
  String? message = 'キャンセル後は元に戻せません。',
  List<AppDialogDetail> details = const [
    (label: '日時', value: '11月24日（火）12:00〜'),
    (label: 'メニュー', value: '全身整体コース'),
  ],
}) => AppDialog(
  tone: tone,
  icon: icon,
  title: 'この予約をキャンセルしますか？',
  message: message,
  details: details,
  confirmLabel: 'キャンセルする',
  cancelLabel: '戻る',
  confirmKey: _confirmKey,
  cancelKey: _cancelKey,
);

/// [size] の画面で、[textScale] の文字の大きさにして、ボタンでダイアログを開ける画面を出す。
/// 開いたダイアログの結果は [results] に入る。[inMobileFrame] なら、アプリと同じく
/// [MobileWidthFrame]（幅 480 までの枠）の中に出す。
Future<void> _pumpOpener(
  WidgetTester tester, {
  required AppDialog dialog,
  required List<bool> results,
  Size size = const Size(390, 844),
  double textScale = 1,
  bool inMobileFrame = false,
}) async {
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('ja'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) {
        final scaled = MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: child!,
        );
        return inMobileFrame ? MobileWidthFrame(child: scaled) : scaled;
      },
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(
              await showAppDialog(context, builder: (_) => dialog),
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

Color? _buttonBackground(WidgetTester tester, Key key) {
  final button = tester.widget<ButtonStyleButton>(
    find.descendant(of: find.byKey(key), matching: find.byType(FilledButton)),
  );
  return button.style?.backgroundColor?.resolve({});
}

Color? _circleColor(WidgetTester tester) {
  final circle = tester.widget<Container>(
    find
        .ancestor(of: find.byType(AppIcon), matching: find.byType(Container))
        .first,
  );
  return (circle.decoration! as BoxDecoration).color;
}

void main() {
  testWidgets('題名・本文・内容の箱・ボタンを上から並べる', (tester) async {
    await _pumpOpener(tester, dialog: _dialog(), results: []);

    double top(Finder finder) => tester.getRect(finder).top;
    final icon = top(find.byType(AppIcon));
    final title = top(find.text('この予約をキャンセルしますか？'));
    final message = top(find.text('キャンセル後は元に戻せません。'));
    final details = top(find.text('日時'));
    final confirm = top(find.byKey(_confirmKey));
    final cancel = top(find.byKey(_cancelKey));
    expect(icon, lessThan(title));
    expect(title, lessThan(message));
    expect(message, lessThan(details));
    expect(details, lessThan(top(find.text('メニュー'))));
    expect(details, lessThan(confirm));
    expect(confirm, lessThan(cancel));
    expect(find.text('全身整体コース'), findsOneWidget);
  });

  for (final (screenWidth, dialogWidth) in [(360, 328), (390, 358)]) {
    testWidgets('幅 $screenWidth の画面では、左右 16 を空けて、幅 $dialogWidth で中央に出す', (
      tester,
    ) async {
      await _pumpOpener(
        tester,
        dialog: _dialog(),
        results: [],
        size: Size(screenWidth.toDouble(), 780),
      );

      final dialog = tester.getRect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(SingleChildScrollView),
        ),
      );
      expect(dialog.width, dialogWidth);
      expect(dialog.left, 16);
    });
  }

  testWidgets('広い画面では、アプリの 480 の枠から左右 16 を空けた幅 448 を上限にする', (
    tester,
  ) async {
    await _pumpOpener(
      tester,
      dialog: _dialog(),
      results: [],
      size: const Size(1200, 800),
      inMobileFrame: true,
    );

    final dialog = tester.getRect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    expect(dialog.width, MobileWidthFrame.maxWidth - 32);
    expect(dialog.center.dx, 600);
  });

  testWidgets('危険な操作は、主ボタンが danger の地、アイコンの丸が dangerSoft の地', (tester) async {
    await _pumpOpener(tester, dialog: _dialog(), results: []);

    expect(_buttonBackground(tester, _confirmKey), AppColors.danger);
    expect(_circleColor(tester), AppColors.dangerSoft);
    expect(
      tester.widget<AppIcon>(find.byType(AppIcon)).color,
      AppColors.danger,
    );
  });

  testWidgets('ふつうの操作は、主ボタンが primary の地、アイコンの丸が soft の地', (tester) async {
    await _pumpOpener(
      tester,
      dialog: _dialog(tone: AppDialogTone.normal, icon: AppIconGlyph.logout),
      results: [],
    );

    expect(_buttonBackground(tester, _confirmKey), AppColors.primary);
    expect(_circleColor(tester), AppColors.soft);
    expect(tester.widget<AppIcon>(find.byType(AppIcon)).color, AppColors.pd);
  });

  testWidgets('注意の知らせは、主ボタンが primary の地、アイコンの丸が dangerSoft の地', (
    tester,
  ) async {
    await _pumpOpener(
      tester,
      dialog: _dialog(tone: AppDialogTone.caution, icon: AppIconGlyph.info),
      results: [],
    );

    expect(_buttonBackground(tester, _confirmKey), AppColors.primary);
    expect(_circleColor(tester), AppColors.dangerSoft);
    expect(
      tester.widget<AppIcon>(find.byType(AppIcon)).color,
      AppColors.danger,
    );
  });

  testWidgets('編集内容の破棄は、上が枠線のボタン（true）、下が primary の主ボタン（false）、 '
      'アイコンの丸が accentSoft の地', (
    tester,
  ) async {
    final results = <bool>[];
    await _pumpOpener(
      tester,
      dialog: _dialog(tone: AppDialogTone.discard, icon: AppIconGlyph.pencil),
      results: results,
    );

    expect(_circleColor(tester), AppColors.accentSoft);
    expect(
      tester.widget<AppIcon>(find.byType(AppIcon)).color,
      AppColors.accent,
    );
    // 上の「保存せずに戻る」は枠線のボタン、下の「編集を続ける」がメインの色の主ボタン。
    expect(
      find.descendant(
        of: find.byKey(_confirmKey),
        matching: find.byType(OutlinedButton),
      ),
      findsOneWidget,
    );
    expect(_buttonBackground(tester, _cancelKey), AppColors.primary);
    expect(
      tester.getTopLeft(find.byKey(_confirmKey)).dy,
      lessThan(tester.getTopLeft(find.byKey(_cancelKey)).dy),
    );

    await tester.tap(find.byKey(_confirmKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('開く'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_cancelKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('開く'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(results, [true, false, false]);
  });

  testWidgets('下のボタンの文字を渡さなければ、主ボタンだけを置く', (tester) async {
    final results = <bool>[];
    await _pumpOpener(
      tester,
      dialog: const AppDialog(
        title: 'もう一度ログインしてください',
        confirmLabel: 'ログイン画面へ',
        confirmKey: _confirmKey,
        cancelKey: _cancelKey,
      ),
      results: results,
    );

    expect(find.byKey(_confirmKey), findsOneWidget);
    expect(find.byKey(_cancelKey), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);

    await tester.tap(find.byKey(_confirmKey));
    await tester.pumpAndSettle();
    expect(results, [true]);
  });

  testWidgets('アイコン・本文・内容の箱は、渡さなければ置かない', (tester) async {
    await _pumpOpener(
      tester,
      dialog: _dialog(icon: null, message: null, details: const []),
      results: [],
    );

    expect(find.byType(AppIcon), findsNothing);
    expect(find.text('キャンセル後は元に戻せません。'), findsNothing);
    expect(find.text('日時'), findsNothing);
    expect(find.byKey(_confirmKey), findsOneWidget);
  });

  testWidgets('一言を渡すと、内容の箱とボタンの間に sub の色で置く', (tester) async {
    await _pumpOpener(
      tester,
      dialog: const AppDialog(
        title: '当日のご予約は、お電話で承ります',
        details: [(label: 'メニュー', value: '全身整体（60分）')],
        note: '空き状況は、お電話の時点で変わっていることがあります。',
        confirmLabel: '電話する',
        cancelLabel: '閉じる',
        confirmKey: _confirmKey,
        cancelKey: _cancelKey,
      ),
      results: [],
    );

    final note = find.text('空き状況は、お電話の時点で変わっていることがあります。');
    expect(note, findsOneWidget);
    expect(tester.widget<Text>(note).style?.color, AppColors.sub);
    expect(
      tester.getRect(find.text('メニュー')).bottom,
      lessThanOrEqualTo(tester.getRect(note).top),
    );
    expect(
      tester.getRect(note).bottom,
      lessThanOrEqualTo(tester.getRect(find.byKey(_confirmKey)).top),
    );
  });

  testWidgets('主ボタンのアイコンを渡すと、主ボタンの中に置き、渡さなければ置かない', (tester) async {
    await _pumpOpener(
      tester,
      dialog: const AppDialog(
        title: '当日のご予約は、お電話で承ります',
        confirmGlyph: AppIconGlyph.phone,
        confirmLabel: '電話する',
        cancelLabel: '閉じる',
        confirmKey: _confirmKey,
        cancelKey: _cancelKey,
      ),
      results: [],
    );

    final glyph = find.descendant(
      of: find.byKey(_confirmKey),
      matching: find.byType(AppIcon),
    );
    expect(glyph, findsOneWidget);
    expect(tester.widget<AppIcon>(glyph).glyph, AppIconGlyph.phone);
    expect(
      find.descendant(
        of: find.byKey(_cancelKey),
        matching: find.byType(AppIcon),
      ),
      findsNothing,
    );
  });

  testWidgets('一言と主ボタンのアイコンは、渡さなければ置かない', (tester) async {
    await _pumpOpener(tester, dialog: _dialog(icon: null), results: []);

    expect(
      find.descendant(
        of: find.byKey(_confirmKey),
        matching: find.byType(AppIcon),
      ),
      findsNothing,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            widget.style?.fontSize == AppSizes.dialogNoteFontSize,
      ),
      findsNothing,
    );
  });

  testWidgets('上のボタンは true、下のボタン・外・端末の戻るは false で閉じる', (tester) async {
    final results = <bool>[];
    await _pumpOpener(tester, dialog: _dialog(), results: results);
    await tester.tap(find.byKey(_confirmKey));
    await tester.pumpAndSettle();
    expect(find.byType(AppDialog), findsNothing);

    await tester.tap(find.text('開く'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_cancelKey));
    await tester.pumpAndSettle();

    await tester.tap(find.text('開く'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(AppDialog), findsNothing);

    await tester.tap(find.text('開く'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AppDialog), findsNothing);

    expect(results, [true, false, false, false]);
  });

  testWidgets('読み上げでは、題名を 1 回だけ読み、画面の名前にする', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpOpener(tester, dialog: _dialog(), results: []);

    final title = find.bySemanticsLabel('この予約をキャンセルしますか？');
    expect(title, findsOneWidget);
    expect(
      tester.getSemantics(title).flagsCollection.namesRoute,
      isTrue,
    );
    semantics.dispose();
  });

  testWidgets('後ろの幕はデザイン案の色', (tester) async {
    await _pumpOpener(tester, dialog: _dialog(), results: []);

    final barrier = tester.widget<ModalBarrier>(find.byType(ModalBarrier).last);
    expect(barrier.color, AppColors.scrim);
  });

  testWidgets('文字の大きさ 2.0・縦の短い画面でも、はみ出さず、動かしてボタンまで届く', (tester) async {
    final results = <bool>[];
    await _pumpOpener(
      tester,
      dialog: _dialog(),
      results: results,
      size: const Size(320, 480),
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
    final scroll = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(Scrollable),
    );
    final viewport = tester.getRect(scroll);
    expect(
      viewport.bottom,
      lessThanOrEqualTo(480),
      reason: 'ダイアログが画面に収まっている',
    );
    // 中身が画面より高く、そのままではボタンが見えない。
    expect(
      tester.getRect(find.byKey(_cancelKey)).top,
      greaterThan(viewport.bottom),
    );

    await tester.scrollUntilVisible(
      find.byKey(_cancelKey),
      100,
      scrollable: scroll,
    );
    await tester.pumpAndSettle();
    final cancel = tester.getRect(find.byKey(_cancelKey));
    expect(cancel.bottom, lessThanOrEqualTo(viewport.bottom));

    await tester.tap(find.byKey(_cancelKey));
    await tester.pumpAndSettle();
    expect(results, [false]);
  });
}
