import 'dart:async';

import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_repository.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/domain/demo_staff_account.dart';

/// 手書きの偽物の認証。登録済みのアカウントをメモリに持つ。
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({AuthUser? signedInUser}) : _user = signedInUser {
    _controller.add(_user);
  }

  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _user;
  var _nextUid = 1;

  /// 登録済みのアカウント（メールアドレス → パスワード）。
  final accounts = <String, String>{
    DemoStaffAccount.email: DemoStaffAccount.password,
  };

  /// メールアドレス → uid。
  final uidsByEmail = <String, String>{DemoStaffAccount.email: 'demo-staff'};

  /// 次の操作で投げるエラー。
  AuthException? nextError;

  /// [reloadCurrentUser] で投げるエラー。
  AuthException? reloadError;

  /// [signOut] で投げるエラー。投げたときは、ログイン状態を変えない。
  AuthException? signOutError;

  /// [signOut] を止めておくための仕掛け。完了させるまでログアウトが終わらない。
  Completer<void>? signOutGate;

  /// 呼ばれた操作の記録。
  final calls = <String>[];

  /// 操作を止めておくための仕掛け。完了させるまで操作が終わらない。
  Completer<void>? gate;

  /// 保存済みのログイン状態を、あとから戻す仕掛け（Web の起動時の再現）。
  ///
  /// 完了させるまで、[currentUser] は null を返し、[watchUser] は何も流さない。
  Completer<void>? restoring;

  @override
  AuthUser? get currentUser => (restoring?.isCompleted ?? true) ? _user : null;

  /// [watchUser] の購読で流すエラー。
  AuthException? watchUserError;

  @override
  Stream<AuthUser?> watchUser() async* {
    final error = watchUserError;
    if (error != null) throw error;
    await restoring?.future;
    yield _user;
    yield* _controller.stream;
  }

  /// ログイン状態を外から変える（認証の失効などの再現）。
  void emit(AuthUser? user) {
    _user = user;
    _controller.add(user);
  }

  Future<void> _run(String call) async {
    calls.add(call);
    await gate?.future;
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
  }

  @override
  Future<void> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    await _run('signIn:$email');
    if (accounts[email] != password) throw const InvalidCredentialException();
    emit(
      AuthUser(
        uid: uidsByEmail[email]!,
        isAnonymous: false,
        email: email,
      ),
    );
  }

  @override
  Future<void> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    await _run('signUp:$name:$email');
    if (accounts.containsKey(email)) throw const EmailAlreadyInUseException();
    accounts[email] = password;
    final uid = 'user-${_nextUid++}';
    uidsByEmail[email] = uid;
    emit(
      AuthUser(uid: uid, isAnonymous: false, email: email, displayName: name),
    );
  }

  @override
  Future<void> signInAnonymously({required String displayName}) async {
    await _run('signInAnonymously:$displayName');
    emit(
      AuthUser(
        uid: 'anon-${_nextUid++}',
        isAnonymous: true,
        displayName: displayName,
      ),
    );
  }

  @override
  Future<void> reloadCurrentUser() async {
    calls.add('reload');
    await gate?.future;
    final error = reloadError;
    if (error != null) throw error;
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    await signOutGate?.future;
    final error = signOutError;
    if (error != null) throw error;
    emit(null);
  }
}
