import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/url/phone_call.dart';
import 'package:reservation_app/core/url/url_opener.dart';

import '../../support/recording_logger.dart';
import '../../support/recording_url_opener.dart';

void main() {
  late RecordingUrlOpener opener;
  late RecordingLogger logger;

  setUp(() {
    opener = RecordingUrlOpener();
    logger = RecordingLogger();
  });

  /// [phoneCaller] で作った処理を返す。作った画面は、返す前に捨てる。
  Future<Future<void> Function()> callerAfterDispose(
    WidgetTester tester,
  ) async {
    late Future<void> Function() caller;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          urlOpenerProvider.overrideWithValue(opener),
          appLoggerProvider.overrideWithValue(logger),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            caller = phoneCaller(ref, '00-0000-0000');
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    // 画面（と ProviderScope）を捨ててから呼ぶ（ダイアログを待つ間に画面がなくなるとき）。
    await tester.pumpWidget(const SizedBox.shrink());
    return caller;
  }

  testWidgets('作った画面がなくなったあとに呼んでも、電話をかけるリンクを開く', (tester) async {
    final caller = await callerAfterDispose(tester);

    await caller();

    expect(opener.opened, [telUri('00-0000-0000')]);
    expect(logger.errors, isEmpty);
  });

  testWidgets('開けるアプリがないときは、記録だけをする', (tester) async {
    opener.result = false;
    final caller = await callerAfterDispose(tester);

    await caller();

    expect(opener.opened, hasLength(1));
    expect(logger.errors, hasLength(1));
  });

  group('WidgetRef を受け取らない形（phoneCallerUsing。#202 要件 9）', () {
    test('電話をかけるリンクを開く', () async {
      final caller = phoneCallerUsing(
        '00-0000-0000',
        opener: opener,
        logger: logger,
      );

      await caller();

      expect(opener.opened, [telUri('00-0000-0000')]);
      expect(logger.errors, isEmpty);
    });

    test('開けるアプリがないときは、記録だけをする', () async {
      opener.result = false;

      await phoneCallerUsing('00-0000-0000', opener: opener, logger: logger)();

      expect(opener.opened, hasLength(1));
      expect(logger.errors, hasLength(1));
    });
  });
}
