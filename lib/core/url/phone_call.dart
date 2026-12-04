import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/url/url_opener.dart';

/// 電話番号 [phoneNumber] に電話をかける（`tel:` のリンクを開く）処理を、リンクを開く
/// [opener] と記録の [logger] で作る。画面は、ViewModel がこれで作った処理を使う
/// （#202 要件 9）。
///
/// 開けるアプリがない（タブレット・シミュレータなど）ときや失敗したときは、
/// 記録だけをして画面はそのままにする（案内の文言は仕様にない）。
Future<void> Function() phoneCallerUsing(
  String phoneNumber, {
  required UrlOpener opener,
  required AppLogger logger,
}) => () async {
  final uri = telUri(phoneNumber);
  try {
    if (!await opener.open(uri)) {
      logger.error('電話をかけるアプリを開けませんでした: $uri');
    }
  } on Object catch (error, stackTrace) {
    logger.error(
      '電話をかけるアプリを開けませんでした: $uri',
      error: error,
      stackTrace: stackTrace,
    );
  }
};
