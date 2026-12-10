import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/application/login_attempt.dart';
import 'package:reservation_app/features/auth/application/signup_attempt.dart';
import 'package:reservation_app/features/auth/application/signup_profile_input.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/profile/domain/profile_draft.dart';
import 'package:reservation_app/features/profile/domain/profile_input.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'signup_view_model.freezed.dart';
part 'signup_view_model.g.dart';

/// アカウント登録の画面（`SignupPage`）に出す値。
@freezed
abstract class SignupUiState with _$SignupUiState {
  const factory SignupUiState({
    /// 登録できるか。エミュレータに接続した開発環境だけ。公開デモのビルドでは、入力は
    /// できるが「登録する」は押せず、その下に案内と「お客さんとして試す」を出す
    /// （#87 要件 26、#134 要件 18）。
    @Default(false) bool signupEnabled,

    /// 「登録する」を押せるか（登録できて、必須の欄がすべて埋まっていて、処理中でない。
    /// #134 要件 19）。
    @Default(false) bool canSubmit,

    /// 登録の処理中か（「登録する」に進行表示を出す）。前に開いていたこの画面で始めた
    /// 登録の処理中も含む（#223）。
    @Default(false) bool signingUp,

    /// ログインの操作（この画面の「お客さんとして試す」と、ログイン画面・ようこそで
    /// 始めたもの）の処理中か。
    @Default(false) bool loggingIn,

    /// 「お客さんとして試す」の処理中か（そのボタンに進行表示を出す）。
    @Default(false) bool tryingAsCustomer,

    /// 最後の登録の失敗。やり直している間も持ったままにする（使用済みのメールアドレスの
    /// 文を出したままにする）。失敗するたびに新しく作られるので、違うものが届いたときに
    /// 通知を出す。
    SignupFailure? signupFailure,

    /// ログインの操作の最後の失敗。失敗するたびに新しく作られる。
    LoginFailure? loginFailure,

    /// 「登録する」を押したときに見つかった、欄ごとの誤り（欄の下にエラーの文を出す）。
    @Default({}) Map<ProfileDraftField, ProfileFieldError> errors,
  }) = _SignupUiState;
  const SignupUiState._();

  /// 処理中か。処理中はどのボタンも押せない。
  bool get busy => signingUp || loggingIn;

  /// 使用済みのメールアドレスか（入力欄の下に出す）。
  bool get emailInUse => signupFailure?.error is EmailAlreadyInUseException;
}

/// 登録の失敗。
///
/// 失敗するたびに新しく作り、`==` は同じ失敗かどうか（同じもの）で比べる。画面は、
/// 違う失敗が届いたときに通知を出す（入力で表示する値が変わっても出し直さず、同じ
/// 例外で続けて失敗しても、失敗するたびに出す。PR #220 のレビュー）。
final class SignupFailure {
  SignupFailure(this.error);

  final AuthException error;
}

/// 「登録する」の結果（#202 要件 14）。登録の失敗の通知は、画面がこの ViewModel を
/// listen して出す（#202 要件 19）。
@freezed
sealed class SignupResult with _$SignupResult {
  /// 確かめに通らなかった（登録していない）。[firstError] は、合わない欄のうち最初の欄
  /// （フォーカスと表示を移す。#134 要件 20）。
  const factory SignupResult.invalid({required ProfileDraftField firstError}) =
      SignupInvalid;

  /// 登録できた（行き先は、ログイン状態の変化で決まる）。
  const factory SignupResult.succeeded() = SignupSucceeded;

  /// 登録に失敗した。
  const factory SignupResult.failed(AuthException error) = SignupFailed;
}

/// アカウント登録の画面の ViewModel（#202 要件 1〜3）。
///
/// [page] は、開いた画面ごとに違う値（画面の `State` が作る）。閉じるアニメーションの
/// 間にもう一度開いても、前の画面の入力・エラーを引き継がないようにするため（#271。
/// `ProfileEditViewModel` と同じ形）。
///
/// - 入力欄の文字・フォーカスは画面が持ち、変わるたびに [editField]・[editAccount] で
///   受け取る。入力チェックの結果と、「登録する」を押せるかは、ここで決める
///   （#202 要件 12）。
/// - 「お客さんとして試す」の中身と状態は `LoginAttempt` が持ち、ようこそ・ログイン画面と
///   共有する（#202 要件 21）。
/// - 登録の処理中は `SignupAttempt` が持つ。処理中に戻って開き直しても、処理中のままに
///   する（#223）。
/// - 時刻は、使うときに時計を読む（生年月日の「今日」。#202 要件 18）。
@riverpod
class SignupViewModel extends _$SignupViewModel {
  // 操作で変わる値は、フィールドに持ち、build が走り直すたびに表示する値に入れ直す
  // （#202 技術的な決定 7）。build が watch しているログインの状態が変わっても、
  // 入力・エラーが消えないようにするため。

  /// 今のプロフィールの項目の入力。
  ProfileDraft _draft = const ProfileDraft();

  String _email = '';
  String _password = '';

  /// 「登録する」を押したときに見つかった、欄ごとの誤り。
  Map<ProfileDraftField, ProfileFieldError> _errors = const {};

  /// 最後の登録の失敗。
  SignupFailure? _signupFailure;

  @override
  SignupUiState build(Object page) {
    final login = ref.watch(loginAttemptProvider);
    return _withInput(
      SignupUiState(
        signupEnabled: ref.watch(appEnvironmentProvider).useEmulator,
        signingUp: ref.watch(signupAttemptProvider),
        loggingIn: login.running != null,
        tryingAsCustomer: login.running == LoginAction.tryAsCustomer,
        loginFailure: login.failure,
      ),
    );
  }

  /// [base] に、入力と登録の操作から決まる値を入れる。
  SignupUiState _withInput(SignupUiState base) {
    final next = base.copyWith(
      signupFailure: _signupFailure,
      errors: _errors,
    );
    return next.copyWith(
      canSubmit: next.signupEnabled && !next.busy && _requiredFilled,
    );
  }

  /// 必須の欄がすべて埋まっているか（#134 要件 19）。
  bool get _requiredFilled =>
      _draft.requiredFilled && _email.trim().isNotEmpty && _password.isNotEmpty;

  /// プロフィールの入力欄 [field] が変わったと、欄が知らせた。[draft] は、そのときの
  /// プロフィールのすべての入力。
  ///
  /// 入力が変わっていれば、知らせた欄のエラーを消す（もう一度「登録する」を押したときに
  /// 確かめ直す）。文字が同じままカーソル・選択が動いたときの知らせでは、エラーを残す
  /// （`ProfileEditViewModel.editField` と同じ。#242）。
  void editField(ProfileDraftField field, ProfileDraft draft) {
    if (draft == _draft) return;
    _draft = draft;
    if (_errors.containsKey(field)) _errors = {..._errors}..remove(field);
    state = _withInput(state);
  }

  /// メールアドレス・パスワードの入力欄が変わった。
  void editAccount({required String email, required String password}) {
    if (email == _email && password == _password) return;
    _email = email;
    _password = password;
    state = _withInput(state);
  }

  /// 生年月日のカレンダーで選べる最後の日（日本時間の今日）。カレンダーを開くときに呼ぶ。
  JstDate birthDateLast() => birthDateLastOf(ref.read(clockProvider).now());

  /// 今の入力を確かめて、アカウントを作ってログインする。作ったアカウントの uid と、
  /// 確かめたプロフィールの項目を、プロフィールを作るところに渡す（#134 要件 27）。
  ///
  /// 公開デモのビルドと、登録の処理中（二度押しと、前に開いていたこの画面で始めた
  /// 登録。#223）は、何もせず `null` を返す。登録の間に画面が閉じて ViewModel が
  /// 破棄されても、登録は続け、結果を返す。
  Future<SignupResult?> signUp() async {
    // 公開デモのビルドでは登録しない（#87 要件 26）。「登録する」を押せなくして
    // いるが、ボタンを通らない呼び出し（入力欄の完了キーなど）が増えても、本番の
    // Firebase Auth にアカウントを作らないよう、ここでも止める。
    if (!ref.read(appEnvironmentProvider).useEmulator) return null;
    // 二度押しは、ここで止める（#202 要件 15）。入力の確かめより先に止め、処理中は
    // エラーの表示もフォーカスも動かさない（手本の ProfileEditViewModel.save と同じ順番）。
    if (ref.read(signupAttemptProvider)) return null;
    final checked = _draft.check(now: ref.read(clockProvider).now());
    final profile = checked.fields;
    if (profile == null) {
      _errors = checked.errors;
      state = _withInput(state);
      return SignupInvalid(firstError: checked.errors.keys.first);
    }
    // 成功すると画面が切り替わってこの ViewModel が破棄されるので、先に取り出しておく。
    final logger = ref.read(appLoggerProvider);
    final repository = ref.read(authRepositoryProvider);
    final attempt = ref.read(signupAttemptProvider.notifier);
    // 前の登録の入力は、ここでは捨てない。時間切れにした前の登録が、あとでアカウントを
    // 作って入力を覚えていることがある（#273）。入力は uid で照らして使うので、ほかの
    // アカウントに使われることはない。
    final input = ref.read(signupProfileInputProvider.notifier);
    final email = _email.trim();
    final password = _password;
    // 処理中の値は SignupAttempt が持ち、終わると（失敗・想定外のエラーでも）戻す。
    return attempt.run<SignupResult>(() async {
      try {
        await repository.signUp(
          email: email,
          password: password,
          onCreated: (uid) => input.remember(uid: uid, fields: profile),
        );
        if (ref.mounted) _setSignupFailure(null);
        return const SignupSucceeded();
      } on AuthException catch (error, stackTrace) {
        // 登録の入力は、ここでも捨てない（失敗した登録は入力を覚えていない。上と同じ
        // 理由。#273）。
        logger.error(
          '新規登録できませんでした',
          error: error.cause ?? error,
          stackTrace: stackTrace,
        );
        if (ref.mounted) _setSignupFailure(SignupFailure(error));
        return SignupFailed(error);
      }
    });
  }

  void _setSignupFailure(SignupFailure? failure) {
    _signupFailure = failure;
    state = _withInput(state);
  }

  /// 「お客さんとして試す」（公開デモのビルドで、「登録する」の下に出す）。処理中は
  /// 何もしない。
  Future<void> tryAsCustomer() =>
      ref.read(loginAttemptProvider.notifier).tryAsCustomer();
}
