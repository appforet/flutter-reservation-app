import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/url/url_opener.dart';

/// 電話番号 [phoneNumber] に電話をかける（`tel:` のリンクを開く）。
///
/// 開けるアプリがない（タブレット・シミュレータなど）ときや失敗したときは、
/// 記録だけをして画面はそのままにする（案内の文言は仕様にない）。
///
/// まだ ViewModel の形に作り直していない画面のためのもの（#202 要件 9）。作り直した
/// 画面は、ViewModel が [phoneCallerUsing] で作った処理を使う。
Future<void> callPhone(WidgetRef ref, String phoneNumber) =>
    phoneCaller(ref, phoneNumber)();

/// [phoneNumber] に電話をかける処理（[callPhone] と同じ）を、[ref] から使うものを
/// 先に読んで作る。ダイアログを待つ間に呼び出し元の画面がなくなることがあるので、
/// 待ったあとに電話をかけるときは、待つ前にこれで作っておく（[ref] を待ったあとに
/// 使わない）。
///
/// まだ ViewModel の形に作り直していない画面のためのもの（#202 要件 9）。作り直した
/// 画面は、ViewModel が [phoneCallerUsing] で作った処理を使う。
Future<void> Function() phoneCaller(WidgetRef ref, String phoneNumber) =>
    phoneCallerUsing(
      phoneNumber,
      opener: ref.read(urlOpenerProvider),
      logger: ref.read(appLoggerProvider),
    );

/// [phoneNumber] に電話をかける処理（[callPhone] と同じ）を、リンクを開く [opener] と
/// 記録の [logger] で作る（`WidgetRef` を受け取らない形。#202 要件 9）。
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
