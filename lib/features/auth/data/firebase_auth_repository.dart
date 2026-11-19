import 'package:firebase_auth/firebase_auth.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/data/firebase_error_mapping.dart';
import 'package:reservation_app/features/auth/domain/auth_repository.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';

/// [AuthRepository] を Firebase Auth で実装したもの。
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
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

  @override
  // 表示名の変更でも流れるよう、authStateChanges ではなく userChanges を使う。
  Stream<AuthUser?> watchUser() => _auth.userChanges().map(_toAuthUser);

  @override
  AuthUser? get currentUser => _toAuthUser(_auth.currentUser);

  @override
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

  @override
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

  @override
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

  @override
  Future<void> reloadCurrentUser() async {
    try {
      await _auth.currentUser?.reload();
    } on FirebaseAuthException catch (error) {
      throw mapSessionError(error);
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
