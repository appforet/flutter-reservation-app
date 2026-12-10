import 'dart:async';

import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/features/auth/application/signup_profile_input.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:reservation_app/features/auth/data/member_repository.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/domain/user_role.dart';
import 'package:reservation_app/features/profile/data/profile_repository.dart';
import 'package:reservation_app/features/profile/domain/profile_seed.dart';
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

/// プロフィールの確かめと作成を待つ時間（技術的な決定 5 の 15 秒。役割と同じ）。
const Duration customerProfileSetupTimeout = memberFirstReadTimeout;

/// お客さん（[uid]）のプロフィールを、サーバーで確かめて、なければ作る（要件 27〜29）。
///
/// お客さんのプロフィールを作るのは、ここ 1 か所だけにする（技術的な決定 6）。
/// uid ごとに 1 つだけ走らせる（このプロバイダーが uid ごとに 1 つ）。ログイン状態は
/// 表示名の変更でも流れ直す（`userChanges`）が、ここでは見ていないので、セッションの
/// 流れが組み直されても、走っているものを待つ。
///
/// セッションの流れが、ログイン状態や役割の購読の失敗でこれを一時的に見なくなっても、
/// 破棄して作り直さないよう、ログインしているアカウントが [uid] でなくなる（ログアウト・
/// 別のアカウントでログイン）までは残す（PR #139 のレビュー）。再試行では読み直す。
///
/// - 作り方は、[uid] のアカウント登録の入力（[signupProfileInputProvider]）があれば
///   それ、なければ [profileSeedOf]（お試しのお客さん・入力が手元にないとき）。
///   アカウントを作った直後は、表示名の保存や登録の入力を渡すところがまだ終わって
///   いないので、終わるのを待ってから読む。
/// - [customerProfileSetupTimeout] の間に終わらなければ、失敗にする。
/// - 作ったときは、そのあとで表示名に「姓 名」を書く（要件 6。失敗しても成功のまま。
///   待たない）。書くのは、そのときもまだ [uid] でログインしているときだけ。
@Riverpod(retry: _noRetry)
Future<void> customerProfileSetup(Ref ref, String uid) async {
  final keepAlive = ref.keepAlive();
  ref.listen(authUserProvider, (_, next) {
    if (next case AsyncData(:final value) when value?.uid != uid) {
      keepAlive.close();
    }
  });
  final auth = ref.read(authRepositoryProvider);
  final profiles = ref.read(profileRepositoryProvider);
  final storeId = ref.read(storeIdProvider);
  final signupInput = ref.read(signupProfileInputProvider.notifier);
  final logger = ref.read(appLoggerProvider);
  try {
    final created = await () async {
      await auth.waitForAccountSetup(uid);
      final user = auth.currentUser;
      // 待っている間にログアウトした（この provider はもう使われない）。
      if (user == null || user.uid != uid) return null;
      final fields =
          signupInput.fieldsFor(uid) ??
          profileSeedOf(
            isAnonymous: user.isAnonymous,
            displayName: user.displayName,
          );
      final created = await profiles.createProfileIfAbsent(
        storeId: storeId,
        uid: uid,
        fields: fields,
      );
      // 作り終わった（すでにあったときも）ので、登録の入力は捨てる。作れなかったときは、
      // 再試行で使うので残す（#134 要件 27・29）。
      signupInput.discard(uid);
      return created ? fields : null;
    }().timeout(customerProfileSetupTimeout);
    if (created != null) {
      unawaited(auth.updateDisplayName(uid: uid, name: created.fullName));
    }
  } on Object catch (error, stackTrace) {
    logger.error(
      'プロフィールを確かめられませんでした（または作れませんでした）',
      error: error,
      stackTrace: stackTrace,
    );
    rethrow;
  }
}

/// 行き先の振り分けに使う、ログイン状態と役割。
///
/// お客さんのときは、プロフィールがあると分かる（または作り終わる）まで、読み込み中に
/// する（要件 28）。スタッフにはプロフィールを作らない（要件 30）。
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
        AsyncData(value: UserRole.staff) => SignedIn(
          user: user,
          role: UserRole.staff,
        ),
        AsyncData(value: UserRole.customer) => switch (ref.watch(
          customerProfileSetupProvider(user.uid),
        )) {
          AsyncData() => SignedIn(user: user, role: UserRole.customer),
          // 再試行で読み直している間は、前の失敗が残っていても読み込み中にする。
          AsyncError(isLoading: true) => const SessionLoading(),
          AsyncError(:final error) => SessionFailed(error),
          AsyncLoading() => const SessionLoading(),
        },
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
