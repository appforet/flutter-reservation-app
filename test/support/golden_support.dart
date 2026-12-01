import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 手元で見た目を比べるゴールデンテストの補助（#156 のテストの方針 1）。
///
/// ゴールデンテストと画像は `test/local_golden/` に置き、コミットしない
/// （`.gitignore` に入っている）。Mac と CI の Linux で文字の描かれ方が違うので、
/// CI には入れない。コミットするのは、この補助だけ。
///
/// ## 使い方
///
/// 見た目を変えない作業（定数や部品をまとめるなど）で、直す前と後を比べる。
///
/// 1. `test/local_golden/` に、直す画面のテストを書く（下の例）。
/// 2. 直す前のコミットで、基準の画像を作る。
///    `fvm flutter test --update-goldens test/local_golden/`
/// 3. 画像を 1 枚開いて、文字が四角ではなく同梱のフォントで描かれていることを確かめる。
/// 4. 直す所の値を一時的に変えて、テストが失敗する（差分に気づける）ことを確かめ、戻す。
///    下の余白は、全体が画像に入っていると差分に出ないので、上か左右の値で確かめる。
/// 5. 直したあとに、`--update-goldens` を付けずに同じテストを流し、すべて通る
///    （差分が 0）ことを確かめる。`fvm flutter test test/local_golden/`
///
/// ## テストの書き方
///
/// 幅は 390、文字の拡大は 1.0 と 2.0 で撮る。高さは、スクロールした先まで入る
/// 大きさにする（390×844 のままだと、下のほうが画像に入らない）。
/// 画面は `AppHarness.pump` と偽物のリポジトリで、共通の部品は `pumpComponent` で出す。
///
/// ```dart
/// void main() {
///   setUpAll(loadBundledFonts);
///
///   for (final textScale in [1.0, 2.0]) {
///     testWidgets('お店（文字の拡大 $textScale）', (tester) async {
///       final app = await AppHarness.pump(
///         tester,
///         auth: FakeAuthRepository(signedInUser: customer),
///         size: const Size(390, 4000),
///         textScale: textScale,
///       );
///       await app.open('/shop');
///
///       expectNothingScrolledOut(tester);
///       await expectLater(
///         find.byType(App),
///         matchesGoldenFile('goldens/shop_x$textScale.png'),
///       );
///     });
///   }
/// }
/// ```
///
/// 進行表示が出る状態（保存中・読み込み中など）は、`pumpAndSettle` を使わず、
/// `tester.pump(時間)` で決まった時点まで進めてから撮る。
///
/// 同梱のフォント（`assets/fonts/` の 5 つの ttf）を、`pubspec.yaml` と同じ family の
/// 名前で読み込む。
///
/// `flutter test` は、`pubspec.yaml` の `fonts` を読み込まない。読み込まないと、
/// 文字がすべて四角で描かれて、書体や太さの違いを比べられない。`setUpAll` で 1 回呼ぶ。
/// Material のアイコンのフォントは読み込まない（アイコンは四角のまま）。
Future<void> loadBundledFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final MapEntry(key: family, value: files) in bundledFontFiles.entries) {
    final loader = FontLoader(family);
    for (final file in files) {
      final bytes = File('assets/fonts/$file').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

/// 同梱のフォントの family の名前と、ファイル（`pubspec.yaml` の `fonts` と同じ）。
const Map<String, List<String>> bundledFontFiles = {
  'ZenMaruGothic': ['ZenMaruGothic-Medium.ttf', 'ZenMaruGothic-Bold.ttf'],
  'NotoSansJP': [
    'NotoSansJP-Regular.ttf',
    'NotoSansJP-Medium.ttf',
    'NotoSansJP-Bold.ttf',
  ],
};

/// 縦にスクロールする部分が、どれもスクロールせずに全部見えていることを確かめる。
///
/// 画像には見えている所だけが入るので、撮る前に呼ぶ。失敗したら、画面の高さを増やす。
void expectNothingScrolledOut(WidgetTester tester) {
  for (final state in tester.stateList<ScrollableState>(
    find.byType(Scrollable),
  )) {
    final position = state.position;
    if (position.axis != Axis.vertical) continue;
    expect(
      position.maxScrollExtent,
      0,
      reason: '縦にスクロールする部分が画面に入りきっていません。画面の高さを増やしてください',
    );
  }
}
