import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'auth_service.g.dart';

/// ほかの機能の画面から使う、認証の処理。
///
/// 画面は認証のリポジトリを直接知らずに、ここを通してログアウトする。
class AuthService {
  AuthService(this.ref);

  final Ref ref;

  /// 書き込みで認証の失効が分かったあとに、ログアウトする（要件 63、技術的な決定 52）。
  ///
  /// ログイン画面への移動は、行き先の振り分けに任せる。失敗はそのまま投げる。
  Future<void> signOutAfterSessionExpired() =>
      ref.read(authRepositoryProvider).signOut();
}

/// 認証のサービス。
@Riverpod(keepAlive: true)
AuthService authService(Ref ref) => AuthService(ref);
