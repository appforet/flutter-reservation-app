import 'package:firebase_core/firebase_core.dart';
import 'package:reservation_app/core/errors/write_exception.dart';

/// 書き込みの失敗を、ドメインのエラーに変える（技術的な決定 52）。
///
/// [permissionDeniedIsConflict] は予約の作成のときだけ `true` にする。予約の作成が
/// `permission-denied` で拒否されるのは、占有の記録がすでにあって作れない
/// （二重予約）ときなので、枠の競合として扱う。それ以外の書き込みでの
/// `permission-denied` は、認証の失効として扱う。
WriteException mapFirestoreWriteError(
  Object error, {
  bool permissionDeniedIsConflict = false,
}) => switch (error) {
  WriteException() => error,
  FirebaseException(code: 'permission-denied')
      when permissionDeniedIsConflict =>
    SlotConflictException(error),
  FirebaseException(
    code: 'permission-denied' ||
        'unauthenticated' ||
        'user-token-expired' ||
        'user-not-found' ||
        'user-disabled' ||
        'invalid-user-token',
  ) =>
    WriteSessionExpiredException(error),
  _ => WriteFailedException(error),
};
