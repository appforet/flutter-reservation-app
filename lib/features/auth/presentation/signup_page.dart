import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/presentation/signup_controller.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 新規登録画面（`/signup`）。エミュレータに接続した開発環境でだけ開ける（要件 12）。
class SignupPage extends ConsumerStatefulWidget {
  const SignupPage({super.key});

  static const nameFieldKey = Key('signup.name');
  static const emailFieldKey = Key('signup.email');
  static const passwordFieldKey = Key('signup.password');
  static const submitButtonKey = Key('signup.submit');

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
    final theme = Theme.of(context);
    final state = ref.watch(signupControllerProvider);
    final busy = state.isLoading;
    final emailInUse = state.error is EmailAlreadyInUseException;

    ref.listen(signupControllerProvider, (_, next) {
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
      showAppSnackBar(context, message, error: true);
    });

    return Scaffold(
      appBar: AppBar(
        // URL で直接開いたときは戻る先がないので、ログイン画面に移る戻るを置く。
        leading: context.canPop()
            ? null
            : BackButton(onPressed: () => context.go(AppRoutes.login)),
        title: Text(l10n.signupTitle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: AutofillGroup(
            child: Column(
              // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
              // spacing の間隔を空けないよう、余白は外側の Column に置く。
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 24,
                  children: [
                    TextField(
                      key: SignupPage.nameFieldKey,
                      controller: _name,
                      autofillHints: const [AutofillHints.name],
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(labelText: l10n.nameLabel),
                    ),
                    TextField(
                      key: SignupPage.emailFieldKey,
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.emailLabel,
                        errorText: emailInUse ? l10n.emailAlreadyInUse : null,
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        TextField(
                          key: SignupPage.passwordFieldKey,
                          controller: _password,
                          obscureText: true,
                          autofillHints: const [AutofillHints.newPassword],
                          decoration: InputDecoration(
                            labelText: l10n.passwordLabel,
                          ),
                        ),
                        Text(
                          l10n.signupNameNote,
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.6,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    // 3 つの入力欄がすべて埋まるまで「登録する」を押せなくする。
                    // 入力のたびに作り直すのは、このボタンだけにする。
                    ListenableBuilder(
                      listenable: Listenable.merge([_name, _email, _password]),
                      builder: (context, _) {
                        final filled =
                            _name.text.trim().isNotEmpty &&
                            _email.text.trim().isNotEmpty &&
                            _password.text.isNotEmpty;
                        return FilledButton(
                          key: SignupPage.submitButtonKey,
                          style: const ButtonStyle(
                            minimumSize: WidgetStatePropertyAll(
                              Size.fromHeight(48),
                            ),
                          ),
                          onPressed: busy || !filled ? null : _signUp,
                          child: busy
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(l10n.signupButton),
                        );
                      },
                    ),
                  ],
                ),
                const SnackBarInsetSpacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
