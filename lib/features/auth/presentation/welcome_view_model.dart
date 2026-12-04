import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/features/auth/application/login_attempt.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'welcome_view_model.freezed.dart';
part 'welcome_view_model.g.dart';

/// ようこその画面（`WelcomePage`）に出す値。
@freezed
abstract class WelcomeUiState with _$WelcomeUiState {
  const factory WelcomeUiState({
    /// ログイン・アカウント登録の画面で始めた操作（「お客さんとして試す」など）の、
    /// 最後の失敗。処理中に戻ると、その画面はもう失敗を出せないので、ようこそが
    /// いちばん上にあるときは、ようこそが出す。
    AuthException? loginError,
  }) = _WelcomeUiState;
}

/// ようこその ViewModel（#202 要件 1〜3）。
///
/// ようこそには、自分の操作はない（ボタンは画面の移動だけ）。ログインの状態
/// （`LoginAttempt`）は、ログイン・アカウント登録の画面と共有する（#202 要件 21）。
@riverpod
class WelcomeViewModel extends _$WelcomeViewModel {
  @override
  WelcomeUiState build() =>
      WelcomeUiState(loginError: ref.watch(loginAttemptProvider).error);
}
