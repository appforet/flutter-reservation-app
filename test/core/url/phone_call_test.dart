import 'package:flutter_test/flutter_test.dart';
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

  group('phoneCallerUsing（#202 要件 9）', () {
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
