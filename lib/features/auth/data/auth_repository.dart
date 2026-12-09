import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/data/firebase_error_mapping.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'auth_repository.g.dart';

/// ログイン・新規登録・お試しが終わらないときに、通信の失敗として扱うまでの時間
/// （要件 6-4 の書き込みと同じ 15 秒。#273）。
const authOperationTimeout = Duration(seconds: 15);

/// 認証（ログイン・新規登録・ログアウト。Firebase Auth）。
///
/// 失敗は `AuthException` の各クラスで投げる。
class AuthRepository {
  AuthRepository({
    required FirebaseAuth auth,
    required AppLogger logger,
    Duration timeout = authOperationTimeout,
  }) : _auth = auth,
       _logger = logger,
       _timeout = timeout;

  final FirebaseAuth _auth;
  final AppLogger _logger;

  /// ログイン・新規登録・お試しを待つ時間。
  final Duration _timeout;

  /// 作っている途中のアカウントの処理（新規登録は登録の入力を渡すところまで、お試しは
  /// 表示名の保存まで）。
  Future<void>? _accountSetup;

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
  }) => _withTimeout(() async {
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
    } on FirebaseAuthException catch (error) {
      throw mapSignInError(error);
    } on Object catch (error, stackTrace) {
      _throwUnexpected(error, stackTrace);
    }
  });

  /// アカウントを作ってログインする。作れたら、すぐに [onCreated] に uid を渡す。
  ///
  /// アカウントを作ると、[onCreated] より先に [watchUser] にログイン状態が流れることが
  /// ある。プロフィールを作るところは [waitForAccountSetup] で [onCreated] が終わるのを
  /// 待つので、登録の入力はそこで渡す（#134 技術的な決定 6）。表示名は、ここでは書かず、
  /// プロフィールを作り終わったあとに「姓 名」を書く（#134 要件 6）。
  ///
  /// 時間切れのあとでアカウントを作れたときも、[onCreated] に uid を渡す（[_withTimeout]）。
  Future<void> signUp({
    required String email,
    required String password,
    required void Function(String uid) onCreated,
  }) => _withTimeout(
    () => _setUpAccount(() async {
      final UserCredential credential;
      try {
        credential = await _auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
      } on FirebaseAuthException catch (error) {
        throw mapSignUpError(error);
      } on Object catch (error, stackTrace) {
        _throwUnexpected(error, stackTrace);
      }
      onCreated(credential.user!.uid);
    }),
  );

  /// 新しい匿名アカウントでログインし、[displayName] を表示名に保存する。時間切れの
  /// あとでログインできたときも、表示名を保存する（[_withTimeout]）。
  Future<void> signInAnonymously({required String displayName}) => _withTimeout(
    () => _setUpAccount(() async {
      final UserCredential credential;
      try {
        credential = await _auth.signInAnonymously();
      } on FirebaseAuthException catch (error) {
        throw mapSignInError(error);
      } on Object catch (error, stackTrace) {
        _throwUnexpected(error, stackTrace);
      }
      await _saveDisplayName(credential.user!, displayName);
    }),
  );

  /// [operation] を行い、[_timeout] たっても終わらなければ、通信の失敗
  /// （`TimeoutException` を元にした `AuthNetworkException`）を投げる（#273）。
  ///
  /// 時間切れにしても、Firebase Auth の通信は止まらない。そのあとで成功したときは、
  /// そのまま受け入れる（ログイン状態の変化で画面が移る。書き込みの時間切れと同じ考え）。
  /// そのため [operation] は止めず、新規登録の登録の入力を渡すところ・お試しの表示名の
  /// 保存も最後まで行い、[waitForAccountSetup] もそれまで待つ。
  Future<void> _withTimeout(Future<void> Function() operation) async {
    try {
      await operation().timeout(_timeout);
    } on TimeoutException catch (error, stackTrace) {
      Error.throwWithStackTrace(AuthNetworkException(error), stackTrace);
    }
  }

  /// ログイン・新規登録・お試しで、`FirebaseAuthException` ではないエラー
  /// （`PlatformException` など）が出たときに、通信の失敗として投げる（#222）。
  ///
  /// 失敗を知らせる所（`LoginAttempt`・`SignupViewModel`）は `AuthException` だけを
  /// 受け止めるので、ほかのエラーのままだと、失敗を知らせられない（ログインでは処理中
  /// からも戻らない）。元の場所が分かるよう、元のスタックトレースのまま投げる。
  static Never _throwUnexpected(Object error, StackTrace stackTrace) =>
      Error.throwWithStackTrace(AuthNetworkException(error), stackTrace);

  /// 作っている途中のアカウントの、表示名の保存（お試し）や登録の入力を渡すところ
  /// （新規登録の `onCreated`）まで（または失敗まで）を待つ。作っている途中でなければ、
  /// すぐに終わる。失敗は投げない。
  ///
  /// アカウントを作ると、それらより前に [watchUser] にログイン状態が流れる。
  /// プロフィールは表示名か登録の入力から作る（要件 10・27）ので、作る前にこれを待つ。
  Future<void> waitForAccountSetup() async => _accountSetup;

  /// [setUp]（アカウントを作り、新規登録は登録の入力を渡し、お試しは表示名を保存する）を、
  /// [waitForAccountSetup] で待てるようにして行う。ログイン状態が流れるより前に、待つものを
  /// 置いておく。
  Future<void> _setUpAccount(Future<void> Function() setUp) async {
    final done = Completer<void>();
    _accountSetup = done.future;
    try {
      await setUp();
    } finally {
      done.complete();
      if (identical(_accountSetup, done.future)) _accountSetup = null;
    }
  }

  /// ログイン中のアカウントが [uid] なら、その表示名を [name] にする（要件 6）。
  ///
  /// 書く前にログアウトしたり、別のアカウントでログインしたりしていたら、何もしない
  /// （別のアカウントの表示名を書き換えない）。お名前はプロフィールから出すので、
  /// 失敗しても投げずに記録だけする。
  Future<void> updateDisplayName({
    required String uid,
    required String name,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.uid != uid) return;
    await _saveDisplayName(user, name);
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
