// E2E テスト（integration_test/）を `flutter drive` で Web（Chrome）で動かすためのドライバ。
// Web では `flutter test integration_test` を使えないので、これを --driver に渡す（docs/development/development.md）。
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver();
