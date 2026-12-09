// E2E テスト（integration_test/）を `flutter drive` で Web（Chrome）で動かすためのドライバ。
// Web では `flutter test integration_test` を使えないので、これを --driver に渡す（docs/development/development.md）。
import 'dart:convert';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  // プロファイルのビルドで動かすテスト（fonts_test.dart）は、落ちても理由の文がログに
  // 出ないので、テストが reportData に残した値を、通ったときも落ちたときもログに出す。
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    if (data != null) {
      // flutter drive のログに出すのが目的なので、print を使う。
      // ignore: avoid_print
      print('reportData: ${jsonEncode(data)}');
    }
    await writeResponseData(data);
  },
);
