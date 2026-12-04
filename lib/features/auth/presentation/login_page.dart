import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_labeled_text_field.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/presentation/login_view_model.dart';
import 'package:reservation_app/features/auth/presentation/password_field.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// ログイン画面（`/login`）。
///
/// 左上の戻るで、ようこそに戻る（#97）。デザイン案の「パスワードをお忘れの方」は
/// 置かない（パスワードの再設定はアカウントの Spec で足す）。
/// 「Appleでサインイン」「Googleでログイン」は準備中で、押すと「準備中です」を出す
/// （#87 要件 12）。デザイン案にない「お客さんとして試す」「スタッフとして試す」は、
/// いちばん下の「デモ」の区切りの下に置く（#87 要件 11）。
///
/// デザイン案: docs/2-basic-design/design/Login.dc.html
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  static const emailFieldKey = Key('login.email');
  static const passwordFieldKey = Key('login.password');
  static const passwordVisibilityKey = Key('login.passwordVisibility');
  static const loginButtonKey = Key('login.submit');
  static const signInWithAppleKey = Key('login.signInWithApple');
  static const signInWithGoogleKey = Key('login.signInWithGoogle');
  static const signupEntryKey = Key('login.signupEntry');
  static const tryAsCustomerKey = Key('login.tryAsCustomer');
  static const tryAsStaffKey = Key('login.tryAsStaff');
  static const backKey = Key('login.back');

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

/// ログイン画面の操作（メールアドレスのログイン・お試しのボタン）の失敗を、
/// 画面下部に出す文言。新規登録画面の「お客さんとして試す」でも使う。
String loginFailureMessage(AppLocalizations l10n, AuthException error) =>
    switch (error) {
      InvalidCredentialException() => l10n.loginFailed,
      TooManyRequestsException() => l10n.tooManyRequests,
      _ => l10n.saveFailed,
    };

class _LoginPageState extends ConsumerState<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  LoginViewModel get _viewModel => ref.read(loginViewModelProvider.notifier);

  void _signIn() {
    // 結果は状態の変化（画面の表示とログイン状態の変化）で受け取る。
    _viewModel.signIn(email: _email.text, password: _password.text).ignore();
  }

  /// 準備中の部品を押したとき。何も保存せず、ログインもしない（#87 要件 12）。
  void _showPreparing() {
    showAppSnackBar(
      context,
      AppLocalizations.of(context).placeholderMessage,
      kind: AppToastKind.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(loginViewModelProvider);
    final viewModel = _viewModel;
    final busy = state.busy;

    ref.listen(loginViewModelProvider, (previous, next) {
      final error = next.loginError;
      // 失敗が新しく届いたときだけ出す（次の操作を始めると、前の失敗は消える）。
      if (error == null || error == previous?.loginError) return;
      if (next.showsInvalidCredential) return;
      // 新規登録画面が上にあるときは、その画面の「お客さんとして試す」の失敗なので、
      // 新規登録画面が出す。前に出ている画面だけが出すことにして、同じ通知を 2 回
      // 出さない（新規登録画面・ようこその listen も同じ条件）。処理中にこの画面から
      // 戻ったときは、ようこそが出す。
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      // 入力欄の下に出せない失敗は、画面下部に出す。
      showAppSnackBar(
        context,
        loginFailureMessage(l10n, error),
        kind: AppToastKind.error,
      );
    });

    return Scaffold(
      // デザイン案の上部のバーは、題名のない戻るだけ（読み上げの見出しも作らない）。
      appBar: AppTopBar(
        backKey: LoginPage.backKey,
        // ようこそから開いたときは、ようこそに戻る。URL で直接開いたときなど、
        // 戻る先がないときは、ようこそに移る。
        onBack: () =>
            context.canPop() ? context.pop() : context.go(AppRoutes.welcome),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: AppSizes.pagePadding,
          child: Column(
            // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
            // spacing の間隔を空けないよう、余白は外側の Column に置く。
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSizes.loginSectionGap,
                children: [
                  _Heading(title: l10n.loginTitle, lead: l10n.loginLead),
                  AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSizes.formGap,
                      children: [
                        AppLabeledTextField(
                          label: l10n.emailLabel,
                          fieldKey: LoginPage.emailFieldKey,
                          controller: _email,
                          hintText: l10n.emailHint,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          textInputAction: TextInputAction.next,
                        ),
                        PasswordField(
                          fieldKey: LoginPage.passwordFieldKey,
                          visibilityKey: LoginPage.passwordVisibilityKey,
                          controller: _password,
                          autofillHints: const [AutofillHints.password],
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: busy ? null : (_) => _signIn(),
                          errorText: state.showsInvalidCredential
                              ? l10n.loginFailed
                              : null,
                        ),
                        AppPrimaryButton(
                          key: LoginPage.loginButtonKey,
                          label: l10n.loginButton,
                          busy: state.signingIn,
                          onPressed: busy ? null : _signIn,
                        ),
                      ],
                    ),
                  ),
                  _TextDivider(label: l10n.loginOrDivider),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSizes.buttonGap,
                    children: [
                      AppOutlinedButton(
                        key: LoginPage.signInWithAppleKey,
                        label: l10n.signInWithApple,
                        tone: AppOutlinedButtonTone.neutral,
                        onPressed: busy ? null : _showPreparing,
                      ),
                      AppOutlinedButton(
                        key: LoginPage.signInWithGoogleKey,
                        label: l10n.signInWithGoogle,
                        tone: AppOutlinedButtonTone.neutral,
                        onPressed: busy ? null : _showPreparing,
                      ),
                    ],
                  ),
                  _SignupPrompt(
                    onPressed: busy
                        ? null
                        : () => context.push(AppRoutes.signup),
                  ),
                  _TextDivider(label: l10n.demoDivider),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSizes.buttonGap,
                    children: [
                      AppOutlinedButton(
                        key: LoginPage.tryAsCustomerKey,
                        label: l10n.tryAsCustomer,
                        busy: state.tryingAsCustomer,
                        onPressed: busy ? null : viewModel.tryAsCustomer,
                      ),
                      AppOutlinedButton(
                        key: LoginPage.tryAsStaffKey,
                        label: l10n.tryAsStaff,
                        tone: AppOutlinedButtonTone.neutral,
                        busy: state.tryingAsStaff,
                        onPressed: busy ? null : viewModel.tryAsStaff,
                      ),
                    ],
                  ),
                ],
              ),
              const SnackBarInsetSpacer(),
            ],
          ),
        ),
      ),
    );
  }
}

/// 大見出し（「ログイン」）と、その下の説明。
class _Heading extends StatelessWidget {
  const _Heading({required this.title, required this.lead});

  final String title;
  final String lead;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSizes.pageTitleGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSizes.pageTitleGap,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(
                fontFamily: AppFonts.heading,
                fontFamilyFallback: AppFonts.headingFallback,
                fontSize: AppSizes.pageTitleFontSize,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
          Text(
            lead,
            style: const TextStyle(
              fontSize: AppSizes.leadFontSize,
              height: AppSizes.leadLineHeight,
              color: AppColors.sub,
            ),
          ),
        ],
      ),
    );
  }
}

/// 文字の入った区切りの線（「または」「デモ」）。
class _TextDivider extends StatelessWidget {
  const _TextDivider({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    const line = Expanded(
      child: Divider(
        height: AppSizes.dividerThickness,
        thickness: AppSizes.dividerThickness,
        color: AppColors.line,
      ),
    );
    return Row(
      spacing: AppSizes.dividerLabelGap,
      children: [
        line,
        Text(
          label,
          style: const TextStyle(
            fontSize: AppSizes.dividerLabelFontSize,
            color: AppColors.sub,
          ),
        ),
        line,
      ],
    );
  }
}

/// 「アカウントをお持ちでない方は 新規登録」。
class _SignupPrompt extends StatelessWidget {
  const _SignupPrompt({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSizes.inlineLinkGap,
      children: [
        Text(
          l10n.signupPrompt,
          style: const TextStyle(
            fontSize: AppSizes.inlineLinkFontSize,
            color: AppColors.sub,
          ),
        ),
        TextButton(
          key: LoginPage.signupEntryKey,
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.pd,
            minimumSize: const Size(0, AppSizes.tapTarget),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: const TextStyle(
              fontFamily: AppFonts.body,
              fontSize: AppSizes.inlineLinkFontSize,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: Text(l10n.signupLink),
        ),
      ],
    );
  }
}
