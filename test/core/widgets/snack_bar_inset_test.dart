import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';

const _list = Key('list');

/// 一覧の下の余白に、通知の分の余白を足す画面を出す。
Future<BuildContext> _pumpList(WidgetTester tester) async {
  late BuildContext pageContext;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) {
            pageContext = context;
            return SnackBarInsetBuilder(
              builder: (context, inset) => ListView(
                key: _list,
                padding: EdgeInsets.only(bottom: inset),
                children: const [Text('行')],
              ),
            );
          },
        ),
      ),
    ),
  );
  return pageContext;
}

double _bottomPadding(WidgetTester tester) =>
    tester.widget<ListView>(find.byKey(_list)).padding!.vertical;

void main() {
  testWidgets('通知がないときは、余白を足さない', (tester) async {
    await _pumpList(tester);

    expect(_bottomPadding(tester), 0);
  });

  testWidgets('通知が出きったら、通知の高さの余白を足し、閉じたら外す', (tester) async {
    final context = await _pumpList(tester);

    showAppSnackBar(context, '保存しました', error: false);
    await tester.pumpAndSettle();

    final height = tester.getSize(find.byType(SnackBar)).height;
    expect(height, greaterThan(0));
    expect(_bottomPadding(tester), height);

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    await tester.pumpAndSettle();

    expect(_bottomPadding(tester), 0);
  });

  testWidgets('時間が過ぎて通知が消えたら、余白を外す', (tester) async {
    final context = await _pumpList(tester);

    showAppSnackBar(context, '保存しました', error: false);
    await tester.pumpAndSettle();
    expect(_bottomPadding(tester), greaterThan(0));

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsNothing);
    expect(_bottomPadding(tester), 0);
  });

  testWidgets('次の通知に替えたら、次の通知の高さの余白にする', (tester) async {
    final context = await _pumpList(tester);

    showAppSnackBar(context, '保存しました', error: false);
    await tester.pumpAndSettle();
    showAppSnackBar(
      context,
      '保存できませんでした。通信状況を確認して、もう一度お試しください。'
              '長い文言は複数の行になり、通知が高くなる。' *
          3,
      error: true,
    );
    await tester.pumpAndSettle();

    expect(
      _bottomPadding(tester),
      tester.getSize(find.byType(SnackBar)).height,
    );
  });

  testWidgets('出てくる途中で消した通知は、余白を足さない', (tester) async {
    final context = await _pumpList(tester);

    showAppSnackBar(context, '保存しました', error: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    await tester.pumpAndSettle();

    expect(_bottomPadding(tester), 0);
  });
}
