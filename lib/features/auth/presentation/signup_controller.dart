import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'signup_controller.g.dart';

/// 新規登録の状態を持つ。成功すると、ログイン状態の変化で行き先が決まる。
///
/// 登録の失敗は、[AuthException] の [AsyncError] として持つ。
@riverpod
class SignupController extends _$SignupController {
  @override
  FutureOr<void> build() {}

  Future<void> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    if (state.isLoading) return;
    state = const AsyncLoading();
    // 成功すると画面が切り替わってこの provider が破棄されるので、先に取り出しておく。
    final logger = ref.read(appLoggerProvider);
    try {
      await ref
          .read(authRepositoryProvider)
          .signUp(name: name.trim(), email: email.trim(), password: password);
      if (!ref.mounted) return;
      state = const AsyncData(null);
    } on AuthException catch (error, stackTrace) {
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
