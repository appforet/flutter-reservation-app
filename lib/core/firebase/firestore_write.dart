import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:reservation_app/core/errors/write_exception.dart';

/// 書き込みが完了しないときに、失敗として扱うまでの時間（要件 59）。
const firestoreWriteTimeout = Duration(seconds: 15);

/// Firestore の書き込み（`runTransaction`）を [write] で行い、失敗をドメインのエラー
/// （[WriteException]）に変えて投げる（技術的な決定 9・52）。
///
/// [timeout] たっても終わらなければ、通信の失敗にする。タイムアウトの後に
/// サーバー側で書き込みが成立していた場合は、リアルタイムの更新で画面に反映される。
/// [permissionDeniedIsConflict] は、予約の作成のときだけ `true` にする。
Future<T> runFirestoreWrite<T>(
  Future<T> Function() write, {
  bool permissionDeniedIsConflict = false,
  Duration timeout = firestoreWriteTimeout,
}) async {
  try {
    return await write().timeout(timeout);
  } on Object catch (error) {
    throw mapFirestoreWriteError(
      error,
      permissionDeniedIsConflict: permissionDeniedIsConflict,
    );
  }
}

/// 書き込みの失敗を、ドメインのエラーに変える（技術的な決定 52）。
WriteException mapFirestoreWriteError(
  Object error, {
  bool permissionDeniedIsConflict = false,
}) => switch (error) {
  WriteException() => error,
  FirebaseException(code: 'permission-denied')
      when permissionDeniedIsConflict =>
    WriteConflictException(error),
  FirebaseException(code: 'unauthenticated' || 'permission-denied') =>
    WriteSessionExpiredException(error),
  _ => WriteNetworkException(error),
};
