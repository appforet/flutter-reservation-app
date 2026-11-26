import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_labeled_text_field.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/presentation/login_controller.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/password_field.dart';
import 'package:reservation_app/features/auth/presentation/signup_controller.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 新規登録画面（`/signup`）。項目はお名前・メールアドレス・パスワードの 3 つ
/// （デザイン案の姓と名・セイとメイ・電話番号・生年月日・規約への同意は、アカウントの
/// Spec で足す）。
///
/// エミュレータに接続した開発環境では登録できる。公開デモのビルドでは、入力はできるが
/// 「登録する」は押せず、その下に案内と「お客さんとして試す」を出す（#87 要件 26）。
///
/// デザイン案: docs/design/SignUp.dc.html
class SignupPage extends ConsumerStatefulWidget {
  const SignupPage({super.key});

  static const nameFieldKey = Key('signup.name');
  static const emailFieldKey = Key('signup.email');
  static const passwordFieldKey = Key('signup.password');
  static const passwordVisibilityKey = Key('signup.passwordVisibility');
  static const submitButtonKey = Key('signup.submit');
  static const closedNoticeKey = Key('signup.closedNotice');
  static const tryAsCustomerKey = Key('signup.tryAsCustomer');

  @override
  ConsumerState<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends ConsumerState<SignupPage> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _signUp() {
    // 公開デモのビルドでは登録しない（#87 要件 26）。「登録する」を押せなくして
    // いるが、ボタンを通らない呼び出し（入力欄の完了キーなど）が増えても、本番の
    // Firebase Auth にアカウントを作らないよう、ここでも止める。
    if (!ref.read(appEnvironmentProvider).useEmulator) return;
    ref
        .read(signupControllerProvider.notifier)
        .signUp(
          name: _name.text,
          email: _email.text,
          password: _password.text,
        )
        .ignore();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final signupEnabled = ref.watch(appEnvironmentProvider).useEmulator;
    final state = ref.watch(signupControllerProvider);
    final login = ref.watch(loginControllerProvider);
    final busy = state.isLoading || login.running != null;
    final emailInUse = state.error is EmailAlreadyInUseException;

    ref
      ..listen(signupControllerProvider, (_, next) {
        // 使用済みのメールアドレスは、入力欄の下に出す。
        final message = switch (next) {
          AsyncError(isLoading: false, error: EmailAlreadyInUseException()) =>
            null,
          AsyncError(isLoading: false, error: TooManyRequestsException()) =>
            l10n.tooManyRequests,
          AsyncError(isLoading: false) => l10n.saveFailed,
          _ => null,
        };
        if (message == null) return;
        showAppSnackBar(context, message, kind: AppToastKind.error);
      })
      // 「お客さんとして試す」の失敗（下にログイン画面やようこそがあっても、ここで出す）。
      ..listen(loginControllerProvider, (_, next) {
        final error = next.error;
        if (error == null) return;
        // 処理中に戻るを押して、この画面が閉じていく途中なら、前に戻った画面
        // （ログイン画面かようこそ）が出す（その画面の listen と同じ条件で、2 回出さない）。
        if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
        showAppSnackBar(
          context,
          loginFailureMessage(l10n, error),
          kind: AppToastKind.error,
        );
      });

    return Scaffold(
      appBar: AppTopBar(
        title: l10n.signupTitle,
        // URL で直接開いたときは戻る先がないので、ようこそに移る（デザイン案の戻る先）。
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
                spacing: AppSizes.signupSectionGap,
                children: [
                  Text(
                    l10n.signupLead,
                    style: const TextStyle(
                      fontSize: AppSizes.leadFontSize,
                      height: AppSizes.leadLineHeight,
                      color: AppColors.sub,
                    ),
                  ),
                  AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSizes.formGap,
                      children: [
                        AppLabeledTextField(
                          label: l10n.nameLabel,
                          fieldKey: SignupPage.nameFieldKey,
                          controller: _name,
                          isRequired: true,
                          hintText: l10n.nameHint,
                          helperText: l10n.signupNameNote,
                          autofillHints: const [AutofillHints.name],
                          textInputAction: TextInputAction.next,
                        ),
                        AppLabeledTextField(
                          label: l10n.emailLabel,
                          fieldKey: SignupPage.emailFieldKey,
                          controller: _email,
                          isRequired: true,
                          hintText: l10n.emailHint,
                          errorText: emailInUse ? l10n.emailAlreadyInUse : null,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          textInputAction: TextInputAction.next,
                        ),
                        PasswordField(
                          fieldKey: SignupPage.passwordFieldKey,
                          visibilityKey: SignupPage.passwordVisibilityKey,
                          controller: _password,
                          isRequired: true,
                          autofillHints: const [AutofillHints.newPassword],
                        ),
                        _SubmitButton(
                          controllers: [_name, _email, _password],
                          enabled: signupEnabled && !busy,
                          busy: state.isLoading,
                          onPressed: _signUp,
                        ),
                        if (!signupEnabled) ...[
                          Text(
                            l10n.signupClosedNotice,
                            key: SignupPage.closedNoticeKey,
                            style: const TextStyle(
                              fontSize: AppSizes.leadFontSize,
                              height: AppSizes.leadLineHeight,
                              color: AppColors.sub,
                            ),
                          ),
                          AppOutlinedButton(
                            key: SignupPage.tryAsCustomerKey,
                            label: l10n.tryAsCustomer,
                            busy: login.running == LoginAction.tryAsCustomer,
                            onPressed: busy
                                ? null
                                : ref
                                      .read(loginControllerProvider.notifier)
                                      .tryAsCustomer,
                          ),
                        ],
                      ],
                    ),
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

/// 「登録する」。3 つの入力欄がすべて埋まるまで押せない。
///
/// 入力のたびに作り直すのは、このボタンだけにする。
class _SubmitButton extends StatelessWidget {
  const _SubmitButton({
    required this.controllers,
    required this.enabled,
    required this.busy,
    required this.onPressed,
  });

  /// お名前・メールアドレス・パスワードの入力。
  final List<TextEditingController> controllers;

  /// 入力のほかの理由で押せないときは `false`（公開デモのビルド・処理中）。
  final bool enabled;

  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(controllers),
      builder: (context, _) {
        final [name, email, password] = controllers;
        final filled =
            name.text.trim().isNotEmpty &&
            email.text.trim().isNotEmpty &&
            password.text.isNotEmpty;
        return AppPrimaryButton(
          key: SignupPage.submitButtonKey,
          label: AppLocalizations.of(context).signupButton,
          busy: busy,
          onPressed: enabled && filled ? onPressed : null,
        );
      },
    );
  }
}
