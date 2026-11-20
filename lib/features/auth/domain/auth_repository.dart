import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'auth_repository.g.dart';

/// 認証（ログイン・新規登録・ログアウト）。
///
/// 失敗は `AuthException` の各クラスで投げる。
abstract interface class AuthRepository {
  /// ログイン中のアカウント。ログイン・ログアウトと、表示名の変更のたびに流れる。
  /// ログインしていないときは `null`。
  Stream<AuthUser?> watchUser();

  /// いまログインしているアカウント。
  AuthUser? get currentUser;

  Future<void> signInWithEmailAndPassword({
    required String email,
    required String password,
  });

  /// アカウントを作ってログインし、[name] を表示名に保存する。
  Future<void> signUp({
    required String name,
    required String email,
    required String password,
  });

  /// 新しい匿名アカウントでログインし、[displayName] を表示名に保存する。
  Future<void> signInAnonymously({required String displayName});

  /// ログイン中のアカウントがまだ有効かをサーバーに確かめる（技術的な決定 53）。
  Future<void> reloadCurrentUser();

  Future<void> signOut();
}

/// 認証のリポジトリ。`app_container.dart` で Firebase の実装に、テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
AuthRepository authRepository(Ref ref) =>
    throw UnimplementedError('app_container.dart またはテストで差し替える');
