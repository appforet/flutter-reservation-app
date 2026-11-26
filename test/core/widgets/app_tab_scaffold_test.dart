import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_tab_bar.dart';
import 'package:reservation_app/core/widgets/app_tab_scaffold.dart';
import 'package:reservation_app/core/widgets/save_button.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

const _lastRow = Key('last-row');
const _save = Key('save');

/// 幅 390・高さ 844 の画面に、下部タブのある外枠と、中の画面 [page] を出す。
Future<void> _pump(WidgetTester tester, Widget page) async {
  tester.view
    ..physicalSize = const Size(390, 844)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ja'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: AppTabScaffold(
        destinations: const [
          AppTabDestination(
            key: Key('tab.0'),
            glyph: AppIconGlyph.home,
            label: 'ホーム',
          ),
          AppTabDestination(
            key: Key('tab.1'),
            glyph: AppIconGlyph.calendar,
            label: '予約一覧',
          ),
        ],
        selectedIndex: 0,
        onSelected: (_) {},
        child: page,
      ),
    ),
  );
}

/// 40 行の一覧。最後の行に [_lastRow] の Key を付ける。
List<Widget> _rows() => [
  for (var i = 0; i < 40; i++)
    SizedBox(
      key: i == 39 ? _lastRow : null,
      height: 56,
      child: Text('行 $i'),
    ),
];

/// 一覧を最後までスクロールする。ListView はまだ並べていない行の高さを見積もるので、
/// 1 回のドラッグでは最後の手前で止まることがある。最後に届くまで繰り返す。
Future<void> _scrollToEnd(WidgetTester tester) async {
  final position = tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position;
  for (var i = 0; i < 5 && position.pixels < position.maxScrollExtent; i++) {
    await tester.drag(find.byType(ListView), const Offset(0, -5000));
    await tester.pumpAndSettle();
  }
  expect(position.pixels, position.maxScrollExtent, reason: '最後まで届いた');
}

Rect _tabBar(WidgetTester tester) => tester.getRect(find.byType(AppTabBar));

void main() {
  testWidgets('タブは画面の下の端に横幅いっぱいに置き、中の画面はタブの上で終わる', (tester) async {
    await _pump(
      tester,
      Scaffold(body: ListView(children: _rows())),
    );

    final bar = _tabBar(tester);
    expect(bar.left, 0);
    expect(bar.right, 390);
    expect(bar.bottom, 844);
    expect(
      tester.getRect(find.byType(ListView)).bottom,
      bar.top,
      reason: '中の画面はタブに隠れない',
    );
  });

  testWidgets('padding を指定しない一覧は、最後の行がタブバーに重ならない位置までスクロールできる', (
    tester,
  ) async {
    await _pump(
      tester,
      Scaffold(body: ListView(children: _rows())),
    );

    await _scrollToEnd(tester);

    expect(
      tester.getRect(find.byKey(_lastRow)).bottom,
      lessThanOrEqualTo(_tabBar(tester).top),
    );
  });

  testWidgets('padding を指定する一覧も、MediaQuery の下の余白（0）を足しても、最後の行がタブバーに重ならない', (
    tester,
  ) async {
    await _pump(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            children: _rows(),
          ),
        ),
      ),
    );

    await _scrollToEnd(tester);

    expect(
      tester.getRect(find.byKey(_lastRow)).bottom,
      lessThanOrEqualTo(_tabBar(tester).top - 16),
    );
  });

  testWidgets('画面の下部の「保存する」は、タブバーの上に出て、一覧の最後の行も隠さない', (tester) async {
    await _pump(
      tester,
      Scaffold(
        body: ListView(children: _rows()),
        bottomNavigationBar: SaveButton(
          buttonKey: _save,
          savingKey: const Key('saving'),
          saving: false,
          onPressed: () {},
        ),
      ),
    );

    final save = tester.getRect(find.byKey(_save));
    expect(save.bottom, lessThanOrEqualTo(_tabBar(tester).top));

    await _scrollToEnd(tester);
    expect(
      tester.getRect(find.byKey(_lastRow)).bottom,
      lessThanOrEqualTo(save.top),
    );
  });

  testWidgets('画面の右下の浮いたボタンは、タブバーの上に出る', (tester) async {
    await _pump(
      tester,
      Scaffold(
        body: ListView(children: _rows()),
        floatingActionButton: FloatingActionButton(
          key: _save,
          onPressed: () {},
          child: const Icon(Icons.add),
        ),
      ),
    );

    expect(
      tester.getRect(find.byKey(_save)).bottom,
      lessThanOrEqualTo(_tabBar(tester).top),
    );
  });

  group('通知が出ている間の一覧の最後の行（#56 の余白と重ねる）', () {
    /// padding を指定し、MediaQuery の下の余白（下のタブの中では 0）を足して、末尾に通知のぶんの余白を置いた一覧。
    Widget paddedList() => Builder(
      builder: (context) => ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          16 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [..._rows(), const SnackBarInsetSpacer()],
      ),
    );

    Future<void> showAndScrollToEnd(WidgetTester tester) async {
      showAppSnackBar(
        tester.element(find.byType(ListView)),
        '保存しました',
        kind: AppToastKind.success,
      );
      await tester.pumpAndSettle();
      await _scrollToEnd(tester);
    }

    testWidgets('最後の行は、浮いた通知にもタブバーにも隠れず、余白も二重にならない', (tester) async {
      await _pump(tester, Scaffold(body: paddedList()));

      await showAndScrollToEnd(tester);

      final snackBar = tester.getRect(find.byType(SnackBar));
      final last = tester.getRect(find.byKey(_lastRow));
      expect(snackBar.bottom, lessThanOrEqualTo(_tabBar(tester).top));
      expect(last.bottom, lessThanOrEqualTo(snackBar.top));
      expect(
        snackBar.top - last.bottom,
        16,
        reason: '一覧の下の余白 16 だけ空く（タブバーのぶんと通知の高さが二重にならない）',
      );
    });

    testWidgets('padding を指定しない一覧でも、最後の行は浮いた通知にもタブバーにも隠れない', (tester) async {
      await _pump(
        tester,
        Scaffold(
          body: ListView(children: [..._rows(), const SnackBarInsetSpacer()]),
        ),
      );

      await showAndScrollToEnd(tester);

      final snackBar = tester.getRect(find.byType(SnackBar));
      expect(snackBar.bottom, lessThanOrEqualTo(_tabBar(tester).top));
      expect(
        tester.getRect(find.byKey(_lastRow)).bottom,
        lessThanOrEqualTo(snackBar.top),
      );
    });

    testWidgets('浮いたボタンのある画面では、最後の行は、ボタンの上に出る通知に隠れない', (tester) async {
      await _pump(
        tester,
        Scaffold(
          body: Builder(
            // ボタンのぶん（88、ホームやメニュー管理と同じ）も空ける一覧。
            builder: (context) => ListView(
              padding: EdgeInsets.only(
                bottom: 88 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [..._rows(), const SnackBarInsetSpacer()],
            ),
          ),
          floatingActionButton: FloatingActionButton(
            key: _save,
            onPressed: () {},
            child: const Icon(Icons.add),
          ),
        ),
      );

      await showAndScrollToEnd(tester);

      final snackBar = tester.getRect(find.byType(SnackBar));
      expect(
        snackBar.bottom,
        lessThanOrEqualTo(tester.getRect(find.byKey(_save)).top),
      );
      expect(
        tester.getRect(find.byKey(_lastRow)).bottom,
        lessThanOrEqualTo(snackBar.top),
      );
    });
  });

  group('画面下部の通知（SnackBar）', () {
    Future<void> showSnackBar(WidgetTester tester) async {
      final context = tester.element(find.byType(ListView));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('保存しました')));
      await tester.pumpAndSettle();
    }

    testWidgets('下部のボタンのない画面では、通知はタブバーの上に出て、下の端まで伸びない', (tester) async {
      await _pump(
        tester,
        Scaffold(body: ListView(children: _rows())),
      );

      await showSnackBar(tester);

      final snackBar = tester.getRect(find.byType(SnackBar));
      expect(snackBar.bottom, lessThanOrEqualTo(_tabBar(tester).top));
      expect(snackBar.height, lessThan(80), reason: 'タブバーのぶんの余白を取り込まない');
    });

    testWidgets('浮いたボタンのある画面では、ボタンは持ち上がらず、通知はボタンの上に重ならずに出る', (
      tester,
    ) async {
      await _pump(
        tester,
        Scaffold(
          body: ListView(children: _rows()),
          floatingActionButton: FloatingActionButton(
            key: _save,
            onPressed: () {},
            child: const Icon(Icons.add),
          ),
        ),
      );
      final before = tester.getRect(find.byKey(_save));

      await showSnackBar(tester);

      final snackBar = tester.getRect(find.byType(SnackBar));
      final button = tester.getRect(find.byKey(_save));
      expect(button, before, reason: 'ボタンは通知の帯の上まで持ち上がらない');
      expect(button.bottom, lessThanOrEqualTo(_tabBar(tester).top));
      expect(snackBar.bottom, lessThanOrEqualTo(button.top));
    });

    testWidgets('下部のボタンのある画面では、通知はボタンの上に出る（#53）', (tester) async {
      await _pump(
        tester,
        Scaffold(
          body: ListView(children: _rows()),
          bottomNavigationBar: SaveButton(
            buttonKey: _save,
            savingKey: const Key('saving'),
            saving: false,
            onPressed: () {},
          ),
        ),
      );

      await showSnackBar(tester);

      expect(
        tester.getRect(find.byType(SnackBar)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byKey(_save)).top),
      );
    });
  });

  testWidgets('中の画面には、下の余白を渡さない（端末の下の安全な領域は、タブが受け持つ）', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    late MediaQueryData inner;
    await _pump(
      tester,
      Builder(
        builder: (context) {
          inner = MediaQuery.of(context);
          return const SizedBox.expand();
        },
      ),
    );

    expect(inner.padding.bottom, 0);
    final bar = _tabBar(tester);
    final label = tester.getRect(find.text('ホーム'));
    expect(
      bar.bottom - label.bottom,
      greaterThanOrEqualTo(34),
      reason: 'タブの名前は、端末の下の安全な領域の上に出る',
    );
  });

  testWidgets('キーボードが出ている間は、中の画面はキーボードの上で終わり、タブはキーボードの後ろに残る', (
    tester,
  ) async {
    late MediaQueryData inner;
    await _pump(
      tester,
      Builder(
        builder: (context) {
          inner = MediaQuery.of(context);
          return const SizedBox.expand(key: _lastRow);
        },
      ),
    );
    final before = _tabBar(tester);

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(tester.getRect(find.byKey(_lastRow)).bottom, 844 - 300);
    expect(inner.viewInsets.bottom, 0, reason: '中の画面は、すでにキーボードの上で終わる');
    expect(_tabBar(tester), before, reason: 'タブは動かない');
  });
}
