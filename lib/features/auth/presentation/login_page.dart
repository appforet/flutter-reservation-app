import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/presentation/login_controller.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// ログイン画面（`/login`）。上部バーは置かない（画面に共通の決まり 7）。
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  static const emailFieldKey = Key('login.email');
  static const passwordFieldKey = Key('login.password');
  static const loginButtonKey = Key('login.submit');
  static const signupEntryKey = Key('login.signupEntry');
  static const signupClosedNoticeKey = Key('login.signupClosedNotice');
  static const tryAsCustomerKey = Key('login.tryAsCustomer');
  static const tryAsStaffKey = Key('login.tryAsStaff');

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _signIn() {
    // 結果は状態の変化（画面の表示とログイン状態の変化）で受け取る。
    ref
        .read(loginControllerProvider.notifier)
        .signIn(email: _email.text, password: _password.text)
        .ignore();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(loginControllerProvider);
    final signupEnabled = ref.watch(appEnvironmentProvider).useEmulator;
    final controller = ref.read(loginControllerProvider.notifier);
    final busy = state.running != null;

    ref.listen(loginControllerProvider, (_, next) {
      final error = next.error;
      if (error == null || next.showsInvalidCredential) return;
      // 入力欄の下に出せない失敗は、画面下部に出す。
      final message = switch (error) {
        InvalidCredentialException() => l10n.loginFailed,
        TooManyRequestsException() => l10n.tooManyRequests,
        _ => l10n.saveFailed,
      };
      showAppSnackBar(context, message, error: true);
    });

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 72, 24, 32),
          child: Column(
            // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
            // spacing の間隔を空けないよう、余白は外側の Column に置く。
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 32,
                children: [
                  const _StoreHeader(),
                  AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 20,
                      children: [
                        TextField(
                          key: LoginPage.emailFieldKey,
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: l10n.emailLabel,
                          ),
                        ),
                        TextField(
                          key: LoginPage.passwordFieldKey,
                          controller: _password,
                          obscureText: true,
                          autofillHints: const [AutofillHints.password],
                          textInputAction: TextInputAction.done,
                          onSubmitted: busy ? null : (_) => _signIn(),
                          decoration: InputDecoration(
                            labelText: l10n.passwordLabel,
                            errorText: state.showsInvalidCredential
                                ? l10n.loginFailed
                                : null,
                          ),
                        ),
                        _ProgressButton.filled(
                          key: LoginPage.loginButtonKey,
                          label: l10n.loginButton,
                          running: state.running == LoginAction.email,
                          onPressed: busy ? null : _signIn,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      _DemoDivider(label: l10n.demoDivider),
                      if (signupEnabled)
                        TextButton(
                          key: LoginPage.signupEntryKey,
                          onPressed: busy
                              ? null
                              : () => context.push(AppRoutes.signup),
                          child: Text(l10n.signupTitle),
                        )
                      else
                        Text(
                          l10n.signupClosedNotice,
                          key: LoginPage.signupClosedNoticeKey,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.7,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      _ProgressButton.tonal(
                        key: LoginPage.tryAsCustomerKey,
                        label: l10n.tryAsCustomer,
                        running: state.running == LoginAction.tryAsCustomer,
                        onPressed: busy ? null : controller.tryAsCustomer,
                      ),
                      _ProgressButton.outlined(
                        key: LoginPage.tryAsStaffKey,
                        label: l10n.tryAsStaff,
                        running: state.running == LoginAction.tryAsStaff,
                        onPressed: busy ? null : controller.tryAsStaff,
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

/// アイコンと店舗名。
class _StoreHeader extends StatelessWidget {
  const _StoreHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      spacing: 16,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: SizedBox.square(
            dimension: 72,
            child: Icon(
              Icons.event_available_outlined,
              size: 36,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
        ),
        Text(
          AppLocalizations.of(context).storeName,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// 区切りの「デモ」。
class _DemoDivider extends StatelessWidget {
  const _DemoDivider({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      spacing: 12,
      children: [
        const Expanded(child: Divider()),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const Expanded(child: Divider()),
      ],
    );
  }
}

enum _ButtonStyle { filled, tonal, outlined }

/// 幅いっぱいのボタン。処理中は文字の代わりに進行表示を出す。
class _ProgressButton extends StatelessWidget {
  const _ProgressButton.filled({
    required this.label,
    required this.running,
    required this.onPressed,
    super.key,
  }) : _style = _ButtonStyle.filled;

  const _ProgressButton.tonal({
    required this.label,
    required this.running,
    required this.onPressed,
    super.key,
  }) : _style = _ButtonStyle.tonal;

  const _ProgressButton.outlined({
    required this.label,
    required this.running,
    required this.onPressed,
    super.key,
  }) : _style = _ButtonStyle.outlined;

  final String label;
  final bool running;
  final VoidCallback? onPressed;
  final _ButtonStyle _style;

  @override
  Widget build(BuildContext context) {
    final child = running
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(label);
    const style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size.fromHeight(48)),
    );
    return switch (_style) {
      _ButtonStyle.filled => FilledButton(
        style: style,
        onPressed: onPressed,
        child: child,
      ),
      _ButtonStyle.tonal => FilledButton.tonal(
        style: style,
        onPressed: onPressed,
        child: child,
      ),
      _ButtonStyle.outlined => OutlinedButton(
        style: style,
        onPressed: onPressed,
        child: child,
      ),
    };
  }
}
