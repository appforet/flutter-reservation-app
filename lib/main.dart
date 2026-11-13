import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/core/environment/firebase_emulator_settings.dart';
import 'package:reservation_app/core/firebase/firebase_initializer.dart';
import 'package:reservation_app/core/logging/app_logger.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Web で URL に `#` を付けない。
  usePathUrlStrategy();

  final container = ProviderContainer();
  final logger = container.read(appLoggerProvider);
  final emulator = container.read(firebaseEmulatorSettingsProvider);
  try {
    await initializeFirebase(emulator: emulator);
  } catch (error, stackTrace) {
    // 起動に失敗したときの画面は仕様で決まっていないので、記録して止める。
    logger.error(
      'Firebase の初期化に失敗しました',
      error: error,
      stackTrace: stackTrace,
    );
    rethrow;
  }
  logger.info(
    emulator == null
        ? 'Firebase に接続しました'
        : 'Firebase のエミュレータ（${emulator.host}）に接続しました',
  );

  runApp(UncontrolledProviderScope(container: container, child: const App()));
}
