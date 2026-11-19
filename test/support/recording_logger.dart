import 'package:reservation_app/core/logging/app_logger.dart';

/// 出力したログを記録する偽物。
class RecordingLogger implements AppLogger {
  final infos = <String>[];
  final errors = <String>[];

  @override
  void info(String message) => infos.add(message);

  @override
  void error(String message, {Object? error, StackTrace? stackTrace}) =>
      errors.add(message);
}
