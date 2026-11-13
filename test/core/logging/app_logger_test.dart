import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/logging/app_logger.dart';

class _RecordingLogger implements AppLogger {
  final messages = <String>[];

  @override
  void info(String message) => messages.add(message);

  @override
  void error(String message, {Object? error, StackTrace? stackTrace}) =>
      messages.add(message);
}

void main() {
  test('ログ出力は既定で開発時のログ出力の実装になる', () {
    final container = ProviderContainer.test();

    expect(container.read(appLoggerProvider), isA<DebugAppLogger>());
  });

  test('開発時のログ出力の実装は例外を投げずに記録する', () {
    const logger = DebugAppLogger();

    expect(() => logger.info('起動しました'), returnsNormally);
    expect(
      () => logger.error(
        '読み込めませんでした',
        error: StateError('失敗'),
        stackTrace: StackTrace.current,
      ),
      returnsNormally,
    );
  });

  test('ログ出力はテストで差し替えられる', () {
    final logger = _RecordingLogger();
    final container = ProviderContainer.test(
      overrides: [appLoggerProvider.overrideWithValue(logger)],
    );

    container.read(appLoggerProvider).error('保存できませんでした');

    expect(logger.messages, ['保存できませんでした']);
  });
}
