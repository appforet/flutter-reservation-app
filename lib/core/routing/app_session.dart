import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/domain/user_role.dart';

part 'app_session.freezed.dart';

/// 行き先の振り分けに使う、ログイン状態と役割。
///
/// 中身が同じなら等しいとする。行き先の振り分け（router の refresh）は、
/// 値が変わったときにだけ走らせるため。
@freezed
sealed class AppSession with _$AppSession {
  /// 起動時の確認、ログイン状態、役割を読み込んでいる。または、お客さんの
  /// プロフィールを確かめている（なければ作っている）。
  const factory AppSession.loading() = SessionLoading;

  /// ログインしていない。
  const factory AppSession.signedOut() = SignedOut;

  /// ログインしていて、役割が分かっている。
  const factory AppSession.signedIn({
    required AuthUser user,
    required UserRole role,
  }) = SignedIn;

  /// 役割の読み込み、またはプロフィールの確かめ・作成に失敗した（認証の失効を除く。
  /// #134 技術的な決定 6）。
  const factory AppSession.failed(Object error) = SessionFailed;
}
