import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/application/signup_profile_input.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'signup_controller.g.dart';

/// 新規登録の状態を持つ。成功すると、ログイン状態の変化で行き先が決まる。
///
/// 登録の失敗は、[AuthException] の [AsyncError] として持つ。
@riverpod
class SignupController extends _$SignupController {
  @override
  FutureOr<void> build() {}

  /// アカウントを作ってログインする。作ったアカウントの uid と [profile]（確かめ済みの
  /// プロフィールの項目）を、プロフィールを作るところに渡す（#134 要件 27）。
  Future<void> signUp({
    required ProfileFields profile,
    required String email,
    required String password,
  }) async {
    if (state.isLoading) return;
    state = const AsyncLoading();
    // 成功すると画面が切り替わってこの provider が破棄されるので、先に取り出しておく。
    final logger = ref.read(appLoggerProvider);
    final input = ref.read(signupProfileInputProvider.notifier)
      // 前の登録の入力が残っていても使わない。
      ..discardAll();
    try {
      await ref
          .read(authRepositoryProvider)
          .signUp(
            email: email.trim(),
            password: password,
            onCreated: (uid) => input.remember(uid: uid, fields: profile),
          );
      if (!ref.mounted) return;
      state = const AsyncData(null);
    } on AuthException catch (error, stackTrace) {
      // 登録の入力は、その登録で作ったアカウントにだけ使う（#134 要件 27）。
      input.discardAll();
      logger.error(
        '新規登録できませんでした',
        error: error.cause ?? error,
        stackTrace: stackTrace,
      );
      if (!ref.mounted) return;
      state = AsyncError(error, stackTrace);
    }
  }
}
