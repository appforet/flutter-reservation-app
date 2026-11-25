import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:reservation_app/features/auth/data/member_repository.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/domain/user_role.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_session_provider.g.dart';

/// 起動時に、ログイン中のアカウントがまだ有効かを確かめる（技術的な決定 53）。
///
/// アカウントの削除などで失効していたらログアウトする。通信の失敗のときは、
/// 確かめられなかったことを記録して、そのまま進む。
@Riverpod(keepAlive: true, retry: _noRetry)
Future<void> startupAuthCheck(Ref ref) async {
  final repository = ref.watch(authRepositoryProvider);
  final logger = ref.read(appLoggerProvider);
  try {
    // Web では保存済みのログイン状態があとから戻り、起動の直後の currentUser は
    // null になる。最初のログイン状態が流れるのを待ってから確かめる。
    final user = await repository.watchUser().first;
    if (user == null) return;
    await repository.reloadCurrentUser();
  } on SessionExpiredException catch (error, stackTrace) {
    logger.error('ログイン中のアカウントが無効です', error: error, stackTrace: stackTrace);
    await repository.signOut();
  } on Object catch (error, stackTrace) {
    // ログイン状態そのものが読めないときは、authUser の側で読み込みの失敗になる。
    logger.error(
      'ログイン中のアカウントを確かめられませんでした',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

/// ログイン中のアカウント。
@Riverpod(keepAlive: true, retry: _noRetry)
Stream<AuthUser?> authUser(Ref ref) =>
    ref.watch(authRepositoryProvider).watchUser();

/// 失敗しても自動では読み直さない。画面の「再試行」で読み直す（要件 58）。
Duration? _noRetry(int retryCount, Object error) => null;

/// [uid] のアカウントの役割。
///
/// 認証の失効で読めなかったときはログアウトする（要件 63）。
@Riverpod(retry: _noRetry)
Stream<UserRole> userRole(Ref ref, String uid) async* {
  // 失敗はログアウトの直後（この provider が破棄された後）にも届くので、
  // 使うものは先に取り出しておく。
  final repository = ref.watch(memberRepositoryProvider);
  final storeId = ref.watch(storeIdProvider);
  final auth = ref.read(authRepositoryProvider);
  final logger = ref.read(appLoggerProvider);
  try {
    // `yield*` ではエラーが catch に届かないので、`await for` で受ける。
    await for (final role in repository.watchRole(storeId: storeId, uid: uid)) {
      yield role;
    }
  } on SessionExpiredException catch (error, stackTrace) {
    // ログアウトした直後にも、読めなくなったことが届く。そのときは何もしない。
    if (auth.currentUser?.uid != uid) return;
    logger.error('役割を読めませんでした（認証の失効）', error: error, stackTrace: stackTrace);
    await auth.signOut();
    rethrow;
  } on Object catch (error, stackTrace) {
    logger.error('役割を読めませんでした', error: error, stackTrace: stackTrace);
    rethrow;
  }
}

/// 行き先の振り分けに使う、ログイン状態と役割。
@Riverpod(keepAlive: true)
AppSession appSession(Ref ref) {
  if (ref.watch(startupAuthCheckProvider).isLoading) {
    return const SessionLoading();
  }
  switch (ref.watch(authUserProvider)) {
    case AsyncData(value: null):
      return const SignedOut();
    case AsyncData(value: final user?):
      return switch (ref.watch(userRoleProvider(user.uid))) {
        AsyncData(value: final role) => SignedIn(user: user, role: role),
        // 再試行で読み直している間は、前の失敗が残っていても読み込み中にする。
        AsyncError(isLoading: true) => const SessionLoading(),
        // ログアウトして、ログインの状態がなくなるのを待つ。
        AsyncError(error: SessionExpiredException()) => const SessionLoading(),
        AsyncError(:final error) => SessionFailed(error),
        AsyncLoading() => const SessionLoading(),
      };
    case AsyncError(isLoading: true):
      return const SessionLoading();
    case AsyncError(:final error):
      return SessionFailed(error);
    case AsyncLoading():
      return const SessionLoading();
  }
}

/// ログイン中のアカウントの ID。ログイン中でなければ `null`。
///
/// お名前や役割の読み直しでログイン状態が変わっても、ID が同じなら値は変わらないので、
/// これを見る provider（予約の購読）は作り直さない。
@riverpod
String? signedInUid(Ref ref) => switch (ref.watch(appSessionProvider)) {
  SignedIn(:final user) => user.uid,
  _ => null,
};
