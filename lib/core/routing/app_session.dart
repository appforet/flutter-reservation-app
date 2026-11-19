import 'package:flutter/foundation.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/domain/user_role.dart';

/// 行き先の振り分けに使う、ログイン状態と役割。
@immutable
sealed class AppSession {
  const AppSession();
}

/// 起動時の確認、ログイン状態、または役割を読み込んでいる。
final class SessionLoading extends AppSession {
  const SessionLoading();
}

/// ログインしていない。
final class SignedOut extends AppSession {
  const SignedOut();
}

/// ログインしていて、役割が分かっている。
///
/// 中身が同じなら等しいとする。行き先の振り分け（router の refresh）は、
/// 値が変わったときにだけ走らせるため。
final class SignedIn extends AppSession {
  const SignedIn({required this.user, required this.role});

  final AuthUser user;
  final UserRole role;

  @override
  bool operator ==(Object other) =>
      other is SignedIn && other.user == user && other.role == role;

  @override
  int get hashCode => Object.hash(user, role);
}

/// 役割の読み込みに失敗した（認証の失効を除く）。
final class SessionFailed extends AppSession {
  const SessionFailed(this.error);

  final Object error;
}
