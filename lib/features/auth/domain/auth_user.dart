import 'package:freezed_annotation/freezed_annotation.dart';

part 'auth_user.freezed.dart';

/// ログインしているアカウント。
@freezed
abstract class AuthUser with _$AuthUser {
  const factory AuthUser({
    /// アカウント（Firebase Auth）の ID。
    required String uid,

    /// 「お客さんとして試す」で作った匿名アカウントか。
    required bool isAnonymous,

    /// メールアドレス。匿名アカウントでは `null`。
    String? email,

    /// お名前（表示名）。
    String? displayName,
  }) = _AuthUser;
}
