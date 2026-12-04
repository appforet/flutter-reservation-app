import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/random/random.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/demo_staff_account.dart';
import 'package:reservation_app/features/auth/domain/guest_name.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'login_attempt.g.dart';

/// ログインの操作。ようこそ・ログイン・アカウント登録の 3 画面から呼ぶ。
enum LoginAction {
  /// メールアドレスとパスワードでログインする。
  email,

  /// 「お客さんとして試す」。
  tryAsCustomer,

  /// 「スタッフとして試す」。
  tryAsStaff,
}

/// ログインの操作の失敗。
///
/// 失敗するたびに新しく作り、`==` は同じ失敗かどうか（同じもの）で比べる。画面は、
/// 違う失敗が届いたときに通知を出す。同じ例外（`const` のものなど）で続けて失敗しても、
/// 失敗するたびに出すため（ViewModel の通知はまとめて届くので、処理中を挟んだかでは
/// 見分けられない。PR #220 のレビュー）。
final class LoginFailure {
  LoginFailure(this.action, this.error);

  /// 失敗した操作。
  final LoginAction action;

  /// 失敗。
  final AuthException error;

  /// 入力欄の下に「メールアドレスまたはパスワードが違います」を出すか（要件 7）。
  /// 出すときは、画面下部には出さない。
  bool get showsInvalidCredential =>
      action == LoginAction.email && error is InvalidCredentialException;
}

/// ログインの状態（[LoginAttempt] が持つ）。
class LoginAttemptState {
  const LoginAttemptState({this.running, this.failure});

  /// 処理中の操作。処理中はどのボタンも押せない。
  final LoginAction? running;

  /// 最後の操作の失敗。次の操作を始めると消える。
  final LoginFailure? failure;

  /// 最後に失敗した操作。
  LoginAction? get failedAction => failure?.action;

  /// 最後の操作の失敗。
  AuthException? get error => failure?.error;

  /// 入力欄の下に「メールアドレスまたはパスワードが違います」を出すか（要件 7）。
  bool get showsInvalidCredential => failure?.showsInvalidCredential ?? false;
}

/// ログインの状態と操作（「ログイン」「お客さんとして試す」「スタッフとして試す」）。
/// 成功すると、ログイン状態の変化で行き先が決まる。
///
/// ようこそ・ログイン・アカウント登録の 3 つの ViewModel が読み、状態を画面ごとに
/// 分けない（#202 要件 21）。次の動きを保つため。
///
/// - ログイン・アカウント登録で始めた処理の途中で戻ると、失敗はようこそが出す。
/// - どれかの画面で処理中の間は、3 画面のどのボタンも押せない。
///
/// 寿命は、読んでいる ViewModel がある間（自動で破棄）。
@riverpod
class LoginAttempt extends _$LoginAttempt {
  @override
  LoginAttemptState build() => const LoginAttemptState();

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
    state = LoginAttemptState(running: action);
    // 成功すると画面が切り替わってこの provider が破棄されるので、先に取り出しておく。
    final logger = ref.read(appLoggerProvider);
    try {
      await operation();
      if (!ref.mounted) return;
      state = const LoginAttemptState();
    } on AuthException catch (error, stackTrace) {
      logger.error(
        'ログインできませんでした',
        error: error.cause ?? error,
        stackTrace: stackTrace,
      );
      if (!ref.mounted) return;
      state = LoginAttemptState(failure: LoginFailure(action, error));
    }
  }
}
