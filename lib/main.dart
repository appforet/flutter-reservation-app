import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/app_container.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Web で URL に `#` を付けない。
  usePathUrlStrategy();
  // 同梱のフォントのライセンスを、アプリの中のライセンスの一覧に出す。
  AppFonts.registerLicenses();

  final container = createAppContainer();
  await startFirebase(container);

  runApp(UncontrolledProviderScope(container: container, child: const App()));
}
