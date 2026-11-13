import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_logger.g.dart';

/// ログの出力先。Crashlytics などに替えるときは、実装を差し替える。
abstract interface class AppLogger {
  void info(String message);

  void error(String message, {Object? error, StackTrace? stackTrace});
}

/// 開発時（デバッグビルド）だけログを出力する実装。リリースビルドでは何もしない。
class DebugAppLogger implements AppLogger {
  const DebugAppLogger();

  static const _name = 'reservation_app';

  @override
  void info(String message) {
    if (!kDebugMode) return;
    developer.log(message, name: _name);
  }

  @override
  void error(String message, {Object? error, StackTrace? stackTrace}) {
    if (!kDebugMode) return;
    developer.log(
      message,
      name: _name,
      level: 1000,
      error: error,
      stackTrace: stackTrace,
    );
  }
}

/// ログ出力。テストでは記録用の実装に差し替える。
@Riverpod(keepAlive: true)
AppLogger appLogger(Ref ref) => const DebugAppLogger();
