import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/widgets/app_glass_tab_bar.dart';
import 'package:reservation_app/core/widgets/app_tab_scaffold.dart';
import 'package:reservation_app/core/widgets/save_button.dart';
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
          AppTabDestination(key: Key('tab.0'), icon: Icons.home, label: 'ホーム'),
          AppTabDestination(key: Key('tab.1'), icon: Icons.list, label: '予約一覧'),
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

Rect _tabBar(WidgetTester tester) =>
    tester.getRect(find.byType(AppGlassTabBar));

void main() {
  testWidgets('タブバーは画面の下に浮いていて、中の画面はタブバーの後ろまで広がる', (tester) async {
    await _pump(
      tester,
      Scaffold(body: ListView(children: _rows())),
    );

    final bar = _tabBar(tester);
    expect(bar.left, 16);
    expect(bar.right, 390 - 16);
    expect(bar.bottom, 844 - 20);
    expect(
      tester.getRect(find.byType(ListView)).bottom,
      844,
      reason: '後ろの画面が透けて見えるよう、中の画面は下の端まで広がる',
    );
  });

  testWidgets('padding を指定しない一覧は、最後の行がタブバーに重ならない位置までスクロールできる', (
    tester,
  ) async {
    await _pump(
      tester,
      Scaffold(body: ListView(children: _rows())),
    );

    await tester.drag(find.byType(ListView), const Offset(0, -5000));
    await tester.pumpAndSettle();

    expect(
      tester.getRect(find.byKey(_lastRow)).bottom,
      lessThanOrEqualTo(_tabBar(tester).top),
    );
  });

  testWidgets('padding を指定する一覧も、外枠が渡す下の余白を足せば、最後の行がタブバーに重ならない', (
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

    await tester.drag(find.byType(ListView), const Offset(0, -5000));
    await tester.pumpAndSettle();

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

    await tester.drag(find.byType(ListView), const Offset(0, -5000));
    await tester.pumpAndSettle();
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

  testWidgets(
    'キーボードが出ている間は、中の画面に渡す下の余白（padding・viewPadding とも）から、キーボードに隠れたぶんを引く',
    (
      tester,
    ) async {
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
      expect(inner.padding.bottom, 20 + AppGlassTabBar.height);
      expect(inner.viewPadding.bottom, 20 + AppGlassTabBar.height);

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      expect(inner.padding.bottom, 0);
      expect(inner.viewPadding.bottom, 0);
      expect(inner.viewInsets.bottom, 0, reason: '中の画面は、すでにキーボードの上で終わる');
    },
  );
}
