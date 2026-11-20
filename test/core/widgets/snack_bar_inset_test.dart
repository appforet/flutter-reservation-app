import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';

const _short = '保存しました';

/// 幅 800 では 1 行に収まらず、通知が高くなる文言。
final String _long =
    '保存できませんでした。通信状況を確認して、もう一度お試しください。'
        '長い文言は複数の行に折り返し、通知が高くなる。' *
    3;

/// 一覧の末尾に、通知の分の余白を置いた画面を出す。
Future<BuildContext> _pumpList(WidgetTester tester) async {
  late BuildContext pageContext;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) {
            pageContext = context;
            return ListView(
              children: const [Text('行'), SnackBarInsetSpacer()],
            );
          },
        ),
      ),
    ),
  );
  return pageContext;
}

double _inset(WidgetTester tester) =>
    tester.getSize(find.byType(SnackBarInsetSpacer)).height;

double _snackBarHeight(WidgetTester tester) =>
    tester.getSize(find.byType(SnackBar)).height;

void main() {
  testWidgets('通知がないときは、余白を足さない', (tester) async {
    await _pumpList(tester);

    expect(_inset(tester), 0);
  });

  testWidgets('通知が出きったら、通知の高さの余白を足し、閉じたら外す', (tester) async {
    final context = await _pumpList(tester);

    showAppSnackBar(context, _short, error: false);
    await tester.pumpAndSettle();

    expect(_snackBarHeight(tester), greaterThan(0));
    expect(_inset(tester), _snackBarHeight(tester));

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    await tester.pumpAndSettle();

    expect(_inset(tester), 0);
  });

  testWidgets('時間が過ぎて通知が消えたら、余白を外す', (tester) async {
    final context = await _pumpList(tester);

    showAppSnackBar(context, _short, error: false);
    await tester.pumpAndSettle();
    expect(_inset(tester), greaterThan(0));

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsNothing);
    expect(_inset(tester), 0);
  });

  testWidgets('次の通知に替えたら、途中で余白を外さずに、次の通知の高さの余白にする', (tester) async {
    final context = await _pumpList(tester);

    showAppSnackBar(context, _short, error: false);
    await tester.pumpAndSettle();
    final first = _snackBarHeight(tester);

    showAppSnackBar(context, _long, error: true);
    // 前の通知が閉じて次の通知が出きるまで、余白は前の通知の高さのまま。
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(_inset(tester), greaterThanOrEqualTo(first));
    }
    await tester.pumpAndSettle();

    final second = _snackBarHeight(tester);
    expect(second, greaterThan(first));
    expect(_inset(tester), second);
  });

  testWidgets('出てくる途中で消した通知は、余白を足さない', (tester) async {
    final context = await _pumpList(tester);

    showAppSnackBar(context, _short, error: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    await tester.pumpAndSettle();

    expect(_inset(tester), 0);
  });

  testWidgets('通知が出ている間に画面の幅が変わって通知が高くなったら、余白も測り直す', (tester) async {
    addTearDown(tester.view.reset);
    final context = await _pumpList(tester);

    showAppSnackBar(context, _long, error: true);
    await tester.pumpAndSettle();
    final wide = _snackBarHeight(tester);

    tester.view.physicalSize =
        const Size(400, 600) * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();

    expect(_snackBarHeight(tester), greaterThan(wide));
    expect(_inset(tester), _snackBarHeight(tester));
  });

  testWidgets('同じ通知が幅の違う 2 つの Scaffold に出ているときは、高いほうの余白にする', (
    tester,
  ) async {
    late BuildContext pageContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Row(
          children: [
            SizedBox(
              width: 300,
              child: Scaffold(
                body: Builder(
                  builder: (context) {
                    pageContext = context;
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
            const Expanded(
              child: Scaffold(
                body: SingleChildScrollView(child: SnackBarInsetSpacer()),
              ),
            ),
          ],
        ),
      ),
    );

    showAppSnackBar(pageContext, _long, error: true);
    await tester.pumpAndSettle();

    final heights = [
      for (final element in find.byType(SnackBar).evaluate())
        (element.renderObject! as RenderBox).size.height,
    ];
    expect(heights, hasLength(2));
    expect(heights[0], isNot(heights[1]));
    expect(_inset(tester), heights.reduce((a, b) => a > b ? a : b));
  });

  testWidgets('通知の Hero のタグは、通知の文言ごとに違う', (tester) async {
    final context = await _pumpList(tester);

    showAppSnackBar(context, _short, error: false);
    await tester.pumpAndSettle();

    final hero = tester.widget<Hero>(
      find.ancestor(of: find.text(_short), matching: find.byType(Hero)),
    );
    expect(hero.tag.toString(), contains(_short));
  });

  testWidgets('SnackBarInsetPadding は、通知が出ている間だけ、中身の下に通知の高さの余白を付ける', (
    tester,
  ) async {
    const body = Key('body');
    late BuildContext pageContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              pageContext = context;
              return const SnackBarInsetPadding(
                child: SizedBox.expand(key: body),
              );
            },
          ),
        ),
      ),
    );
    final full = tester.getRect(find.byKey(body));

    showAppSnackBar(pageContext, _short, error: false);
    await tester.pumpAndSettle();

    expect(
      tester.getRect(find.byKey(body)).bottom,
      tester.getRect(find.byType(SnackBar)).top,
    );

    ScaffoldMessenger.of(pageContext).hideCurrentSnackBar();
    await tester.pumpAndSettle();

    expect(tester.getRect(find.byKey(body)), full);
  });
}
