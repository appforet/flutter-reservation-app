import 'package:firebase_auth/firebase_auth.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/data/firebase_error_mapping.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'auth_repository.g.dart';

/// 認証（ログイン・新規登録・ログアウト。Firebase Auth）。
///
/// 失敗は `AuthException` の各クラスで投げる。
class AuthRepository {
  AuthRepository({
    required FirebaseAuth auth,
    required AppLogger logger,
  }) : _auth = auth,
       _logger = logger;

  final FirebaseAuth _auth;
  final AppLogger _logger;

  static AuthUser? _toAuthUser(User? user) => user == null
      ? null
      : AuthUser(
          uid: user.uid,
          isAnonymous: user.isAnonymous,
          email: user.email,
          displayName: user.displayName,
        );

  /// ログイン中のアカウント。ログイン・ログアウトと、表示名の変更のたびに流れる。
  /// ログインしていないときは `null`。
  // 表示名の変更でも流れるよう、authStateChanges ではなく userChanges を使う。
  Stream<AuthUser?> watchUser() => _auth.userChanges().map(_toAuthUser);

  /// いまログインしているアカウント。
  AuthUser? get currentUser => _toAuthUser(_auth.currentUser);

  Future<void> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
    } on FirebaseAuthException catch (error) {
      throw mapSignInError(error);
    }
  }

  /// アカウントを作ってログインし、[name] を表示名に保存する。
  Future<void> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final UserCredential credential;
    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      throw mapSignUpError(error);
    }
    await _saveDisplayName(credential.user!, name);
  }

  /// 新しい匿名アカウントでログインし、[displayName] を表示名に保存する。
  Future<void> signInAnonymously({required String displayName}) async {
    final UserCredential credential;
    try {
      credential = await _auth.signInAnonymously();
    } on FirebaseAuthException catch (error) {
      throw mapSignInError(error);
    }
    await _saveDisplayName(credential.user!, displayName);
  }

  /// 作った直後のアカウントに、お名前を表示名として保存する（要件 9）。
  ///
  /// アカウントはもう作られてログインしているので、保存に失敗しても
  /// ログインは失敗にせず、記録だけする。
  Future<void> _saveDisplayName(User user, String name) async {
    try {
      await user.updateDisplayName(name);
      // FirebaseAuthException 以外（PlatformException など）でも、ログインは成功のままにする。
    } on Object catch (error, stackTrace) {
      _logger.error(
        'お名前を表示名に保存できませんでした',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// ログイン中のアカウントがまだ有効かをサーバーに確かめる（技術的な決定 53）。
  Future<void> reloadCurrentUser() async {
    try {
      await _auth.currentUser?.reload();
    } on FirebaseAuthException catch (error) {
      throw mapSessionError(error);
    }
  }

  Future<void> signOut() => _auth.signOut();
}

/// 認証のリポジトリ。テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
AuthRepository authRepository(Ref ref) => AuthRepository(
  auth: FirebaseAuth.instance,
  logger: ref.watch(appLoggerProvider),
);
