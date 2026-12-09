// E2E テスト: Web 版が、フォントのファイルをアプリと同じ場所からだけ読む
// （要件 6-2「フォントは同梱し、実行時に取りに行きません」、総合テスト ST-067 の手順 3、#234）。
//
// ブラウザが読んだファイルの一覧（Resource Timing。`performance.getEntriesByType`）から、
// フォントのファイルを取り出し、どれもアプリと同じ場所（オリジン）にあることを確かめる。
// Flutter の Web のエンジンは、同梱したフォントにない字を描くときや、決まった名前のフォント
// （Roboto）がないときに、fonts.gstatic.com から読みに行くことがある（#234・#249）。
//
// このテストは、プロファイルのビルドで動かす（Makefile の INTEGRATION_PROFILE_TESTS）。
// ブラウザが記録するのは既定で 250 件までで、デバッグのビルドは起動の時点でスクリプトだけで
// それを超え、そのあとに読むフォントの記録が捨てられるため。テストが始まってから記録の枠を
// 広げても、起動の時点のフォントには間に合わない。
//
// 確かめるのは、ようこそとログインの画面で読むフォントだけである。同梱のフォントにない字
// （絵文字など）を描いたときの経路（#249）は、ここでは見ていない。
//
// 前提と実行の方法は、reservation_test.dart と同じ（docs/development/development.md）。
import 'dart:js_interop';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/app_container.dart';
import 'package:reservation_app/core/environment/firebase_emulator_settings.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/welcome_page.dart';

import 'support.dart';

/// ブラウザが読んだファイルの記録（Resource Timing の 1 件）。
extension type _ResourceEntry(JSObject _) implements JSObject {
  /// 読んだファイルの URL。
  external String get name;
}

@JS('performance.getEntriesByType')
external JSArray<_ResourceEntry> _entriesByType(String type);

/// フォントのファイルの拡張子。
final _fontFile = RegExp(r'\.(ttf|otf|woff2?)$', caseSensitive: false);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  setUpAll(() async {
    container = createAppContainer();
    // 本物の Firebase には接続しない（reservation_test.dart と同じ）。
    expect(
      container.read(firebaseEmulatorSettingsProvider),
      isNotNull,
      reason: '--dart-define-from-file=config/dev.json を付けて実行してください',
    );
    await startFirebase(container);
  });

  tearDownAll(() => container.dispose());

  testWidgets('ようこそとログインの画面のフォントを、アプリと同じ場所からだけ読む（ST-067）', (
    tester,
  ) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const App()),
    );
    await pumpUntilFound(tester, find.byKey(WelcomeKeys.login));
    await tapWhenFound(tester, find.byKey(WelcomeKeys.login));
    await pumpUntilFound(tester, find.byKey(LoginPage.tryAsCustomerKey));
    // フォントを読み終えるのを待つ。
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final fonts = [
      for (final entry in _entriesByType('resource').toDart)
        if (_fontFile.hasMatch(Uri.parse(entry.name).path))
          Uri.parse(entry.name),
    ];
    final origin = Uri.base.origin;
    // 同梱したフォント（本文の NotoSansJP など）を読んだ記録がなければ、記録の取り方が
    // 壊れているので、確かめたことにならない。
    expect(
      fonts.map((font) => font.path),
      contains(endsWith('NotoSansJP-Regular.ttf')),
      reason: '読んだフォント: $fonts',
    );
    expect(
      fonts.where((font) => font.origin != origin),
      isEmpty,
      reason: 'アプリの場所: $origin、読んだフォント: $fonts',
    );
  });
}
