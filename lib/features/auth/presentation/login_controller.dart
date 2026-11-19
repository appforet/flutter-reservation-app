import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/random/random.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_repository.dart';
import 'package:reservation_app/features/auth/domain/demo_staff_account.dart';
import 'package:reservation_app/features/auth/domain/guest_name.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'login_controller.g.dart';

/// ログイン画面の操作。
enum LoginAction {
  /// メールアドレスとパスワードでログインする。
  email,

  /// 「お客さんとして試す」。
  tryAsCustomer,

  /// 「スタッフとして試す」。
  tryAsStaff,
}

/// ログイン画面の状態。
class LoginState {
  const LoginState({this.running, this.failedAction, this.error});

  /// 処理中の操作。処理中はどのボタンも押せない。
  final LoginAction? running;

  /// 最後に失敗した操作。
  final LoginAction? failedAction;

  /// 最後の操作の失敗。
  final AuthException? error;

  /// 入力欄の下に「メールアドレスまたはパスワードが違います」を出すか（要件 7）。
  bool get showsInvalidCredential =>
      failedAction == LoginAction.email && error is InvalidCredentialException;
}

/// ログイン画面の状態を持つ。成功すると、ログイン状態の変化で行き先が決まる。
@riverpod
class LoginController extends _$LoginController {
  @override
  LoginState build() => const LoginState();

  Future<void> signIn({required String email, required String password}) =>
      _run(LoginAction.email, () async {
        // iOS と Android の SDK は、空の入力に入力の不備ではなく channel-error を
        // 返すので、送らずに「違います」にする。
        if (email.trim().isEmpty || password.isEmpty) {
          throw const InvalidCredentialException();
        }
        await ref
            .read(authRepositoryProvider)
            .signInWithEmailAndPassword(
              email: email.trim(),
              password: password,
            );
      });

  /// 新しい匿名アカウントでログインし、`ゲスト-` に 4 桁の英数字を続けたお名前を付ける。
  Future<void> tryAsCustomer() => _run(
    LoginAction.tryAsCustomer,
    () => ref
        .read(authRepositoryProvider)
        .signInAnonymously(
          displayName: generateGuestName(ref.read(randomProvider)),
        ),
  );

  /// 共用のデモ用スタッフアカウントで、入力なしでログインする。
  Future<void> tryAsStaff() => _run(
    LoginAction.tryAsStaff,
    () => ref
        .read(authRepositoryProvider)
        .signInWithEmailAndPassword(
          email: DemoStaffAccount.email,
          password: DemoStaffAccount.password,
        ),
  );

  Future<void> _run(
    LoginAction action,
    Future<void> Function() operation,
  ) async {
    if (state.running != null) return;
    state = LoginState(running: action);
    // 成功すると画面が切り替わってこの provider が破棄されるので、先に取り出しておく。
    final logger = ref.read(appLoggerProvider);
    try {
      await operation();
      if (!ref.mounted) return;
      state = const LoginState();
    } on AuthException catch (error, stackTrace) {
      logger.error(
        'ログインできませんでした',
        error: error.cause ?? error,
        stackTrace: stackTrace,
      );
      if (!ref.mounted) return;
      state = LoginState(failedAction: action, error: error);
    }
  }
}
