import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_labeled_text_field.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/presentation/login_controller.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/password_field.dart';
import 'package:reservation_app/features/auth/presentation/signup_controller.dart';
import 'package:reservation_app/features/profile/domain/profile_draft.dart';
import 'package:reservation_app/features/profile/domain/profile_input.dart';
import 'package:reservation_app/features/profile/presentation/profile_form_fields.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 新規登録画面（`/signup`、#134 要件 13〜24・26）。
///
/// 項目は、デザイン案のとおり、姓・名・セイ・メイ・電話番号・メールアドレス・パスワード・
/// 生年月日。生年月日のほかは必須。規約への同意は出さない（設定の Spec で足す）。
///
/// - 「登録する」は、必須の欄が埋まるまで押せない。押したときにプロフィールの項目を
///   確かめ、合わない欄の下にエラーの文を出して最初の欄にフォーカスと表示を移し、
///   登録しない（#134 要件 19・20。決まりはプロフィール編集と同じ）。メールアドレス・
///   パスワードは、今のまま Firebase Auth のエラーを出す。
/// - 登録すると、入れた項目でプロフィールを作る（作るのはセッションの流れ。
///   `SignupProfileInput` で、作ったアカウントの uid と一緒に渡す）。
///
/// エミュレータに接続した開発環境では登録できる。公開デモのビルドでは、入力はできるが
/// 「登録する」は押せず、その下に案内と「お客さんとして試す」を出す（#87 要件 26、
/// #134 要件 18）。
///
/// デザイン案: docs/2-basic-design/design/SignUp.dc.html
class SignupPage extends ConsumerStatefulWidget {
  const SignupPage({super.key});

  static const emailFieldKey = Key('signup.email');
  static const passwordFieldKey = Key('signup.password');
  static const passwordVisibilityKey = Key('signup.passwordVisibility');
  static const birthDateClearKey = Key('signup.birthDateClear');
  static const submitButtonKey = Key('signup.submit');
  static const closedNoticeKey = Key('signup.closedNotice');
  static const tryAsCustomerKey = Key('signup.tryAsCustomer');

  /// プロフィールの項目 [field] の入力欄（お身体についてはない）。
  static Key field(ProfileDraftField field) =>
      ValueKey('signup.field:${field.name}');

  @override
  ConsumerState<SignupPage> createState() => _SignupPageState();
}

/// 登録の画面の、文字で入れるプロフィールの欄（並びの順）。
const List<ProfileDraftField> _textFields = [
  ProfileDraftField.lastName,
  ProfileDraftField.firstName,
  ProfileDraftField.lastNameKana,
  ProfileDraftField.firstNameKana,
  ProfileDraftField.phoneNumber,
];

class _SignupPageState extends ConsumerState<SignupPage> {
  final Map<ProfileDraftField, TextEditingController> _controllers = {
    for (final field in _textFields) field: TextEditingController(),
  };
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _birthDateText = TextEditingController();
  final Map<ProfileDraftField, FocusNode> _focusNodes = {
    for (final field in [..._textFields, ProfileDraftField.birthDate])
      field: FocusNode(),
  };
  final Map<ProfileDraftField, GlobalKey> _fieldKeys = {
    for (final field in [..._textFields, ProfileDraftField.birthDate])
      field: GlobalKey(),
  };

  JstDate? _birthDate;

  /// 「登録する」を押したときに見つかった、欄ごとの誤り。
  Map<ProfileDraftField, ProfileFieldError> _errors = const {};

  @override
  void initState() {
    super.initState();
    for (final MapEntry(key: field, value: controller)
        in _controllers.entries) {
      controller.addListener(() => _clearError(field));
    }
    for (final field in profileKanaFields) {
      final node = _focusNodes[field]!;
      node.addListener(() {
        if (!node.hasFocus) convertKanaIn(_controllers[field]!);
      });
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _email.dispose();
    _password.dispose();
    _birthDateText.dispose();
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// 直した欄のエラーは消す（もう一度「登録する」を押したときに確かめ直す）。
  void _clearError(ProfileDraftField field) {
    if (!_errors.containsKey(field)) return;
    setState(() => _errors = {..._errors}..remove(field));
  }

  void _setBirthDate(JstDate? date) {
    setState(() => _birthDate = date);
    _clearError(ProfileDraftField.birthDate);
  }

  String _text(ProfileDraftField field) => _controllers[field]!.text;

  /// 今のプロフィールの項目の入力。
  ProfileDraft get _draft => ProfileDraft(
    lastName: _text(ProfileDraftField.lastName),
    firstName: _text(ProfileDraftField.firstName),
    lastNameKana: _text(ProfileDraftField.lastNameKana),
    firstNameKana: _text(ProfileDraftField.firstNameKana),
    phoneNumber: _text(ProfileDraftField.phoneNumber),
    birthDate: _birthDate,
  );

  /// 必須の欄がすべて埋まっているか（#134 要件 19）。
  bool get _requiredFilled =>
      _draft.requiredFilled &&
      _email.text.trim().isNotEmpty &&
      _password.text.isNotEmpty;

  void _signUp() {
    // 公開デモのビルドでは登録しない（#87 要件 26）。「登録する」を押せなくして
    // いるが、ボタンを通らない呼び出し（入力欄の完了キーなど）が増えても、本番の
    // Firebase Auth にアカウントを作らないよう、ここでも止める。
    if (!ref.read(appEnvironmentProvider).useEmulator) return;
    for (final field in profileKanaFields) {
      convertKanaIn(_controllers[field]!);
    }
    final result = _draft.check(now: ref.read(clockProvider).now());
    final profile = result.fields;
    if (profile == null) {
      setState(() => _errors = result.errors);
      final first = result.errors.keys.first;
      revealProfileField(
        focusNode: _focusNodes[first]!,
        fieldKey: _fieldKeys[first]!,
      );
      return;
    }
    ref
        .read(signupControllerProvider.notifier)
        .signUp(profile: profile, email: _email.text, password: _password.text)
        .ignore();
  }

  Future<void> _pickBirthDate() async {
    final picked = await pickProfileBirthDate(
      context,
      today: birthDateLastOf(ref.read(clockProvider).now()),
      current: _birthDate,
    );
    if (picked == null || !mounted) return;
    _setBirthDate(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final signupEnabled = ref.watch(appEnvironmentProvider).useEmulator;
    final state = ref.watch(signupControllerProvider);
    final login = ref.watch(loginControllerProvider);
    final busy = state.isLoading || login.running != null;
    final emailInUse = state.error is EmailAlreadyInUseException;
    // 読むだけの欄の文は、描くたびに今の値にそろえる。
    final birthDateText = profileBirthDateText(l10n, _birthDate);
    if (_birthDateText.text != birthDateText) {
      _birthDateText.text = birthDateText;
    }
    final birthDate = _birthDate;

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

    Widget text(
      ProfileDraftField field,
      String label, {
      required String hintText,
      String? helperText,
      TextInputType? keyboardType,
      List<String>? autofillHints,
    }) => AppLabeledTextField(
      key: _fieldKeys[field],
      label: label,
      fieldKey: SignupPage.field(field),
      controller: _controllers[field],
      focusNode: _focusNodes[field],
      isRequired: true,
      hintText: hintText,
      helperText: helperText,
      errorText: profileFieldErrorText(l10n, field, _errors[field]),
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      textInputAction: TextInputAction.next,
    );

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
                        ProfileFieldPair(
                          first: text(
                            ProfileDraftField.lastName,
                            l10n.profileLastNameLabel,
                            hintText: l10n.signupLastNameHint,
                            autofillHints: const [AutofillHints.familyName],
                          ),
                          second: text(
                            ProfileDraftField.firstName,
                            l10n.profileFirstNameLabel,
                            hintText: l10n.signupFirstNameHint,
                            autofillHints: const [AutofillHints.givenName],
                          ),
                        ),
                        ProfileFieldPair(
                          first: text(
                            ProfileDraftField.lastNameKana,
                            l10n.profileLastNameKanaLabel,
                            hintText: l10n.signupLastNameKanaHint,
                          ),
                          second: text(
                            ProfileDraftField.firstNameKana,
                            l10n.profileFirstNameKanaLabel,
                            hintText: l10n.signupFirstNameKanaHint,
                          ),
                        ),
                        text(
                          ProfileDraftField.phoneNumber,
                          l10n.profilePhoneNumberLabel,
                          hintText: l10n.signupPhoneNumberHint,
                          helperText: l10n.signupPhoneNumberNote,
                          keyboardType: TextInputType.phone,
                          autofillHints: const [AutofillHints.telephoneNumber],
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
                          hintText: l10n.signupPasswordHint,
                          autofillHints: const [AutofillHints.newPassword],
                        ),
                        AppLabeledTextField(
                          key: _fieldKeys[ProfileDraftField.birthDate],
                          label: l10n.profileBirthDateLabel,
                          fieldKey: SignupPage.field(
                            ProfileDraftField.birthDate,
                          ),
                          controller: _birthDateText,
                          focusNode: _focusNodes[ProfileDraftField.birthDate],
                          readOnly: true,
                          onTap: () => unawaited(_pickBirthDate()),
                          hintText: l10n.signupBirthDateHint,
                          helperText: l10n.signupBirthDateNote,
                          errorText: profileFieldErrorText(
                            l10n,
                            ProfileDraftField.birthDate,
                            _errors[ProfileDraftField.birthDate],
                          ),
                          // 任意なので、選んだあとは空に戻せる（#134 要件 24）。
                          suffixIcon: birthDate == null
                              ? null
                              : IconButton(
                                  key: SignupPage.birthDateClearKey,
                                  tooltip: l10n.profileBirthDateClear,
                                  onPressed: () => _setBirthDate(null),
                                  icon: const AppIcon(AppIconGlyph.close),
                                  iconSize: AppSizes.inputIconSize,
                                  color: AppColors.sub,
                                ),
                        ),
                        _SubmitButton(
                          listenable: Listenable.merge([
                            ..._controllers.values,
                            _email,
                            _password,
                          ]),
                          filled: () => _requiredFilled,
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

/// 「登録する」。必須の欄がすべて埋まるまで押せない（#134 要件 19）。
///
/// 入力のたびに作り直すのは、このボタンだけにする。
class _SubmitButton extends StatelessWidget {
  const _SubmitButton({
    required this.listenable,
    required this.filled,
    required this.enabled,
    required this.busy,
    required this.onPressed,
  });

  /// 必須の欄の入力。
  final Listenable listenable;

  /// 必須の欄がすべて埋まっているか。
  final bool Function() filled;

  /// 入力のほかの理由で押せないときは `false`（公開デモのビルド・処理中）。
  final bool enabled;

  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) => AppPrimaryButton(
        key: SignupPage.submitButtonKey,
        label: AppLocalizations.of(context).signupButton,
        busy: busy,
        onPressed: enabled && filled() ? onPressed : null,
      ),
    );
  }
}
