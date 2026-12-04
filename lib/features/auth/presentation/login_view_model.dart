import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/features/auth/application/login_attempt.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'login_view_model.freezed.dart';
part 'login_view_model.g.dart';

/// ログイン画面（`LoginPage`）に出す値。
@freezed
abstract class LoginUiState with _$LoginUiState {
  const factory LoginUiState({
    /// 「ログイン」の処理中か（そのボタンに進行表示を出す）。
    @Default(false) bool signingIn,

    /// 「お客さんとして試す」の処理中か。
    @Default(false) bool tryingAsCustomer,

    /// 「スタッフとして試す」の処理中か。
    @Default(false) bool tryingAsStaff,

    /// 最後の操作の失敗（ログイン・アカウント登録の画面で始めたものを含む）。
    AuthException? loginError,

    /// 入力欄の下に「メールアドレスまたはパスワードが違います」を出すか（要件 7）。
    /// 出すときは、画面下部には出さない。
    @Default(false) bool showsInvalidCredential,
  }) = _LoginUiState;
  const LoginUiState._();

  /// 処理中か。処理中はどのボタンも押せない（ほかの画面で始めた処理中を含む）。
  bool get busy => signingIn || tryingAsCustomer || tryingAsStaff;
}

/// ログイン画面の ViewModel（#202 要件 1〜3）。
///
/// ログインの中身と状態は `LoginAttempt` が持ち、ようこそ・アカウント登録の画面と
/// 共有する（#202 要件 21）。成功すると、ログイン状態の変化で行き先が決まる。
/// 失敗は、画面がこの ViewModel を listen して出す（#202 要件 19）。
@riverpod
class LoginViewModel extends _$LoginViewModel {
  @override
  LoginUiState build() {
    final attempt = ref.watch(loginAttemptProvider);
    return LoginUiState(
      signingIn: attempt.running == LoginAction.email,
      tryingAsCustomer: attempt.running == LoginAction.tryAsCustomer,
      tryingAsStaff: attempt.running == LoginAction.tryAsStaff,
      loginError: attempt.error,
      showsInvalidCredential: attempt.showsInvalidCredential,
    );
  }

  LoginAttempt get _attempt => ref.read(loginAttemptProvider.notifier);

  /// メールアドレスとパスワードでログインする。処理中は何もしない。
  Future<void> signIn({required String email, required String password}) =>
      _attempt.signIn(email: email, password: password);

  /// 「お客さんとして試す」。処理中は何もしない。
  Future<void> tryAsCustomer() => _attempt.tryAsCustomer();

  /// 「スタッフとして試す」。処理中は何もしない。
  Future<void> tryAsStaff() => _attempt.tryAsStaff();
}
