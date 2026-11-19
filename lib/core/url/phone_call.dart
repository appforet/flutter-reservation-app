import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/url/url_opener.dart';

/// 電話番号 [phoneNumber] に電話をかける（`tel:` のリンクを開く）。
///
/// 開けるアプリがない（タブレット・シミュレータなど）ときや失敗したときは、
/// 記録だけをして画面はそのままにする（案内の文言は仕様にない）。
Future<void> callPhone(WidgetRef ref, String phoneNumber) async {
  final logger = ref.read(appLoggerProvider);
  final uri = telUri(phoneNumber);
  try {
    if (!await ref.read(urlOpenerProvider).open(uri)) {
      logger.error('電話をかけるアプリを開けませんでした: $uri');
    }
  } on Object catch (error, stackTrace) {
    logger.error(
      '電話をかけるアプリを開けませんでした: $uri',
      error: error,
      stackTrace: stackTrace,
    );
  }
}
