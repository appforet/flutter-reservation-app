import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

/// 書き込み [write] を行い、結果を、保存の状態（技術的な決定 26）にして返す。
/// 成功は [AsyncData]、失敗は [WriteException] の [AsyncError]。失敗は [logger] に記録する。
///
/// 書き込みの間に画面が閉じて、provider が破棄されることがある。[write] が使う
/// リポジトリや店舗の ID と [logger] は、呼び出す前に `ref` から読んでおく。
Future<AsyncValue<T>> runWriteForState<T>({
  required AppLogger logger,
  required String failureMessage,
  required Future<T> Function() write,
}) async {
  try {
    return AsyncData(await write());
  } on Object catch (error, stackTrace) {
    // リポジトリは WriteException に変えて投げるが、それ以外の失敗でも処理中のまま
    // 止まらないよう、すべて捕まえてドメインのエラーにする（通信の失敗として扱う）。
    final writeError = mapFirestoreWriteError(error);
    logger.error(
      failureMessage,
      error: writeError.cause ?? writeError,
      stackTrace: stackTrace,
    );
    return AsyncError(writeError, stackTrace);
  }
}
