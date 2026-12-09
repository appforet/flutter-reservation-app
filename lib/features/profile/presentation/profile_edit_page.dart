import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/profile_edit_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_labeled_text_field.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/leave_guard.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/profile/domain/profile_draft.dart';
import 'package:reservation_app/features/profile/presentation/profile_edit_view_model.dart';
import 'package:reservation_app/features/profile/presentation/profile_form_fields.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// プロフィール編集の画面の Key（文言の変更で壊れないもの）。
abstract final class ProfileEditKeys {
  static const email = Key('profileEdit.email');
  static const birthDateClear = Key('profileEdit.birthDateClear');
  static const save = Key('profileEdit.save');
  static const saving = Key('profileEdit.saving');
  static const demoNotice = Key('profileEdit.demoNotice');

  /// [field] の入力欄。
  static Key field(ProfileDraftField field) =>
      ValueKey('profileEdit.field:${field.name}');
}

/// プロフィール編集（`/mypage/profile`、#134 要件 35〜42、ユーザーストーリー 2・4・5）。
///
/// 姓・名・セイ・メイ・電話番号・メールアドレス（読むだけ）・生年月日・お身体について
/// （任意）と「保存する」を並べる。
///
/// - 必須の欄（姓・名・セイ・メイ・電話番号）には、アカウント登録と同じ必須の印を付ける
///   （#240。デザイン案にはない印。docs/2-basic-design/design-system.md の「今のずれと提案」）。
/// - 開いたときは、今のプロフィールの値を入れて出す。一度入れた値は、編集のあいだに
///   プロフィールが変わっても上書きしない（#134 要件 37）。読み込み中・読めないとき
///   （作ったあとにドキュメントがなくなったときを含む）は、進行表示とエラーと「再試行」。
/// - 「保存する」は、必須の欄が埋まるまで押せない。押したときに確かめ、合わない欄の下に
///   エラーの文を出して最初の欄にフォーカスと表示を移す（#134 要件 19・20）。
/// - 変更がなければ、書き込まずにマイページに戻る。保存できたら、マイページに戻って
///   「保存しました」と出す。保存の処理中は、入力と戻るを止める（#134 要件 39・40）。
/// - 保存の失敗は、画面にとどまって通知を出す（認証の失効なら D-11。#134 要件 41）。
/// - 公開デモのビルドでは、入力欄の上に、本物の情報を入れないよう注意書きを出す
///   （デモ用スタッフアカウントは公開していて、スタッフはプロフィールを読めるため）。
/// - 入力が開いたときの値から変わっていれば、上部のバーの戻る・端末の戻る・下のタブで
///   離れる前に D-09 を出す（#134 要件 42）。Web 版のブラウザの戻るなどでは出さない。
///
/// デザイン案: docs/2-basic-design/design/ProfileEdit.dc.html
class ProfileEditPage extends ConsumerStatefulWidget {
  const ProfileEditPage({super.key});

  @override
  ConsumerState<ProfileEditPage> createState() => _ProfileEditPageState();
}

/// 文字で入れる欄（生年月日はカレンダーで選ぶので含めない）。
const List<ProfileDraftField> _textFields = [
  ProfileDraftField.lastName,
  ProfileDraftField.firstName,
  ProfileDraftField.lastNameKana,
  ProfileDraftField.firstNameKana,
  ProfileDraftField.phoneNumber,
  ProfileDraftField.bodyNote,
];

class _ProfileEditPageState extends ConsumerState<ProfileEditPage> {
  final Map<ProfileDraftField, TextEditingController> _controllers = {
    for (final field in _textFields) field: TextEditingController(),
  };
  final _birthDateText = TextEditingController();
  final _emailText = TextEditingController();
  final Map<ProfileDraftField, FocusNode> _focusNodes = {
    for (final field in ProfileDraftField.values) field: FocusNode(),
  };
  final Map<ProfileDraftField, GlobalKey> _fieldKeys = {
    for (final field in ProfileDraftField.values) field: GlobalKey(),
  };

  /// 開いたときの値を、入力欄に入れたか（一度だけ入れる）。
  bool _seeded = false;

  /// 開いたときの値を入力欄に入れている途中か（その間は ViewModel に知らせない）。
  bool _seeding = false;

  JstDate? _birthDate;

  /// 保存できて、マイページに戻っているところか（もう確かめずに離れる）。
  bool _leaving = false;

  /// この画面の ViewModel を、ほかの画面（閉じている途中の、同じルートの画面）と
  /// 分けるための値（#221）。
  final _page = Object();

  ProfileEditViewModelProvider get _provider =>
      profileEditViewModelProvider(_page);

  ProfileEditViewModel get _viewModel => ref.read(_provider.notifier);

  @override
  void initState() {
    super.initState();
    for (final MapEntry(key: field, value: controller)
        in _controllers.entries) {
      controller.addListener(() => _onFieldChanged(field));
    }
    for (final field in profileKanaFields) {
      final node = _focusNodes[field]!;
      node.addListener(() {
        if (!node.hasFocus) _convertKana(field);
      });
    }
    // 届いた値の反映は、描画（build）ではなく、届いたときに行う。最初の 1 回だけ。
    ref.listenManual(
      _provider.select((state) => state.initial),
      (_, initial) {
        if (initial != null && !_seeded) _seed(initial);
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _birthDateText.dispose();
    _emailText.dispose();
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// 開いたときの値 [draft] を、入力欄に入れる。ViewModel は同じ値を持っているので、
  /// 入れている間は知らせない。
  void _seed(ProfileDraft draft) {
    _seeded = true;
    _seeding = true;
    _controllers[ProfileDraftField.lastName]!.text = draft.lastName;
    _controllers[ProfileDraftField.firstName]!.text = draft.firstName;
    _controllers[ProfileDraftField.lastNameKana]!.text = draft.lastNameKana;
    _controllers[ProfileDraftField.firstNameKana]!.text = draft.firstNameKana;
    _controllers[ProfileDraftField.phoneNumber]!.text = draft.phoneNumber;
    _controllers[ProfileDraftField.bodyNote]!.text = draft.bodyNote;
    _setBirthDate(draft.birthDate);
    _seeding = false;
  }

  /// [field] の欄のひらがなを、カタカナに変える（#134 要件 22）。
  void _convertKana(ProfileDraftField field) =>
      convertKanaIn(_controllers[field]!);

  /// [field] の欄が変わったことを、ViewModel に知らせる（入力が変わっていれば、その欄の
  /// エラーが消える）。
  void _onFieldChanged(ProfileDraftField field) {
    if (_seeding) return;
    _viewModel.editField(field, _draft);
  }

  void _setBirthDate(JstDate? date) {
    setState(() => _birthDate = date);
    _onFieldChanged(ProfileDraftField.birthDate);
  }

  String _text(ProfileDraftField field) => _controllers[field]!.text;

  /// 今の入力。
  ProfileDraft get _draft => ProfileDraft(
    lastName: _text(ProfileDraftField.lastName),
    firstName: _text(ProfileDraftField.firstName),
    lastNameKana: _text(ProfileDraftField.lastNameKana),
    firstNameKana: _text(ProfileDraftField.firstNameKana),
    phoneNumber: _text(ProfileDraftField.phoneNumber),
    birthDate: _birthDate,
    bodyNote: _text(ProfileDraftField.bodyNote),
  );

  /// 離れてよいか（#134 要件 40・42）。保存の処理中は離れない。入力が変わっていれば
  /// D-09 を出し、「保存せずに戻る」なら離れてよい。
  Future<bool> _confirmLeave() async {
    if (_leaving) return true;
    final state = ref.read(_provider);
    if (state.saving) return false;
    if (!state.changed) return true;
    return showAppDialog(
      context,
      builder: (_) => const DiscardChangesDialog(),
    );
  }

  /// 上部のバーの戻る・端末の戻るで、確かめてからマイページに戻る。
  Future<void> _leave() async {
    if (!await _confirmLeave() || !mounted) return;
    _leaving = true;
    context.go(AppRoutes.mypage);
  }

  Future<void> _save() async {
    profileKanaFields.forEach(_convertKana);
    // 保存の間に画面がなくなっても結果を知らせられるよう、先に取り出しておく。
    final router = GoRouter.of(context);
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final viewModel = _viewModel;
    final onFailure = WriteFailureHandler(
      context,
      signOut: viewModel.signOutAfterSessionExpired,
    );
    switch (await viewModel.save()) {
      case null:
        // 保存の処理中（二度押し）。何もしない。
        break;
      case ProfileSaveInvalid(:final firstError):
        if (mounted) _showFirstError(firstError);
      case ProfileSaveUnchanged():
        // 変更がなければ、書き込まずに戻る（#134 要件 39）。
        if (mounted) {
          _leaving = true;
          router.go(AppRoutes.mypage);
        }
      case ProfileSaveNotSignedIn():
        // ログアウトの途中など。何もしないと押しても何も起きないので、保存できなかった
        // ことを知らせる（行き先の振り分けが、このあと画面を移す。PR #141 のレビュー）。
        if (mounted) showWriteFailed(context);
      case ProfileSaveFailed(:final error):
        await onFailure(error);
      case ProfileSaveSucceeded():
        if (mounted) {
          _leaving = true;
          router.go(AppRoutes.mypage);
        }
        showAppSnackBarOn(
          messenger,
          l10n.saved,
          kind: AppToastKind.success,
          messageKey: WriteFeedbackKeys.succeeded,
        );
    }
  }

  /// 合わない欄のうち、最初の [field] にフォーカスと表示を移す（#134 要件 20）。
  void _showFirstError(ProfileDraftField field) => revealProfileField(
    focusNode: _focusNodes[field]!,
    fieldKey: _fieldKeys[field]!,
  );

  Future<void> _pickBirthDate() async {
    if (ref.read(_provider).saving) return;
    final picked = await pickProfileBirthDate(
      context,
      today: _viewModel.birthDateLast(),
      current: _birthDate,
    );
    if (picked == null || !mounted) return;
    _setBirthDate(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(_provider);
    final emailText = state.email ?? l10n.profileEmailUnregistered;
    // 読むだけの欄の文は、描くたびに今の値にそろえる。
    if (_emailText.text != emailText) _emailText.text = emailText;
    final birthDateText = profileBirthDateText(l10n, _birthDate);
    if (_birthDateText.text != birthDateText) {
      _birthDateText.text = birthDateText;
    }
    return LeaveGuard(
      check: _confirmLeave,
      child: PopScope(
        // 変わっていないときは、そのまま戻す。変わっているとき・保存の処理中は、
        // 確かめてから戻す（保存の処理中は戻さない）。
        canPop: !state.saving && !state.changed,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_leave());
        },
        child: Scaffold(
          appBar: AppTopBar(
            title: l10n.profileEditTitle,
            onBack: () => unawaited(_leave()),
          ),
          // 最初の値を入れるまでは、読み込み中・エラーと「再試行」をこの部品で出す。
          // 入れたあとに読めなくなったとき（ドキュメントがなくなったなど）は、入力欄を
          // 出したまま、その上にエラーと「再試行」を出す（入力を見えないまま捨てさせない。
          // PR #141 のレビュー）。
          body: state.initial == null
              ? AsyncSection(
                  value: state.profile,
                  onRetry: _viewModel.retry,
                  // 値が届いた直後で、まだ反映していない間は、読み込み中のままにする。
                  data: (_) => const LoadingSection(),
                )
              : _form(l10n, state),
        ),
      ),
    );
  }

  /// 入力欄と「保存する」。読めなくなったときは、いちばん上にエラーと「再試行」を出す。
  Widget _form(AppLocalizations l10n, ProfileEditUiState state) {
    final enabled = !state.saving;
    final birthDate = _birthDate;
    Widget text(
      ProfileDraftField field,
      String label, {
      TextInputType? keyboardType,
      List<String>? autofillHints,
      TextInputAction textInputAction = TextInputAction.next,
    }) => _ProfileTextField(
      key: _fieldKeys[field],
      label: label,
      fieldKey: ProfileEditKeys.field(field),
      controller: _controllers[field]!,
      focusNode: _focusNodes[field]!,
      enabled: enabled,
      errorText: profileFieldErrorText(l10n, field, state.errors[field]),
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
    );
    return SingleChildScrollView(
      // 下は、MediaQuery の下の余白（下のタブの中では 0）を足す。
      padding: AppSizes.pagePadding.add(
        EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSizes.formGap,
        children: [
          if (state.loadFailed) LoadFailedSection(onRetry: _viewModel.retry),
          if (state.showDemoNotice)
            Text(
              l10n.profileDemoNotice,
              key: ProfileEditKeys.demoNotice,
              style: const TextStyle(
                fontSize: AppSizes.leadFontSize,
                height: AppSizes.leadLineHeight,
                color: AppColors.sub,
              ),
            ),
          ProfileFieldPair(
            first: text(
              ProfileDraftField.lastName,
              l10n.profileLastNameLabel,
              autofillHints: const [AutofillHints.familyName],
            ),
            second: text(
              ProfileDraftField.firstName,
              l10n.profileFirstNameLabel,
              autofillHints: const [AutofillHints.givenName],
            ),
          ),
          ProfileFieldPair(
            first: text(
              ProfileDraftField.lastNameKana,
              l10n.profileLastNameKanaLabel,
            ),
            second: text(
              ProfileDraftField.firstNameKana,
              l10n.profileFirstNameKanaLabel,
            ),
          ),
          text(
            ProfileDraftField.phoneNumber,
            l10n.profilePhoneNumberLabel,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            textInputAction: TextInputAction.done,
          ),
          // 読むだけで直せず、押しても何も起きない（#134 要件 38）。
          ExcludeFocus(
            child: IgnorePointer(
              child: AppLabeledTextField(
                label: l10n.profileEmailLabel,
                fieldKey: ProfileEditKeys.email,
                controller: _emailText,
                readOnly: true,
              ),
            ),
          ),
          AppLabeledTextField(
            key: _fieldKeys[ProfileDraftField.birthDate],
            label: l10n.profileBirthDateLabel,
            fieldKey: ProfileEditKeys.field(ProfileDraftField.birthDate),
            controller: _birthDateText,
            focusNode: _focusNodes[ProfileDraftField.birthDate],
            readOnly: true,
            enabled: enabled,
            onTap: () => unawaited(_pickBirthDate()),
            errorText: profileFieldErrorText(
              l10n,
              ProfileDraftField.birthDate,
              state.errors[ProfileDraftField.birthDate],
            ),
            // 任意なので、選んだあとは空に戻せる（#134 要件 24）。
            suffixIcon: birthDate == null
                ? null
                : IconButton(
                    key: ProfileEditKeys.birthDateClear,
                    tooltip: l10n.profileBirthDateClear,
                    onPressed: enabled ? () => _setBirthDate(null) : null,
                    icon: const AppIcon(AppIconGlyph.close),
                    iconSize: AppSizes.inputIconSize,
                    color: AppColors.sub,
                  ),
          ),
          AppLabeledTextField(
            key: _fieldKeys[ProfileDraftField.bodyNote],
            label: l10n.profileBodyNoteLabel,
            fieldKey: ProfileEditKeys.field(ProfileDraftField.bodyNote),
            controller: _controllers[ProfileDraftField.bodyNote],
            focusNode: _focusNodes[ProfileDraftField.bodyNote],
            enabled: enabled,
            hintText: l10n.profileBodyNoteHint,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            minLines: ProfileEditSizes.bodyNoteMinLines,
            maxLines: null,
            errorText: profileFieldErrorText(
              l10n,
              ProfileDraftField.bodyNote,
              state.errors[ProfileDraftField.bodyNote],
            ),
          ),
          AppPrimaryButton(
            key: ProfileEditKeys.save,
            label: l10n.saveButton,
            busy: state.saving,
            busyKey: ProfileEditKeys.saving,
            onPressed: state.canSave ? () => unawaited(_save()) : null,
          ),
          // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
          const SnackBarInsetSpacer(),
        ],
      ),
    );
  }
}

/// 1 行の必須の入力欄（姓・名・セイ・メイ・電話番号）。ラベルの横に必須の印を付ける
/// （#240。アカウント登録と同じ印）。
class _ProfileTextField extends StatelessWidget {
  const _ProfileTextField({
    required this.label,
    required this.fieldKey,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.errorText,
    required this.keyboardType,
    required this.autofillHints,
    required this.textInputAction,
    super.key,
  });

  final String label;
  final Key fieldKey;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final String? errorText;
  final TextInputType? keyboardType;
  final List<String>? autofillHints;
  final TextInputAction textInputAction;

  @override
  Widget build(BuildContext context) => AppLabeledTextField(
    label: label,
    fieldKey: fieldKey,
    controller: controller,
    focusNode: focusNode,
    enabled: enabled,
    errorText: errorText,
    isRequired: true,
    keyboardType: keyboardType,
    autofillHints: autofillHints,
    textInputAction: textInputAction,
  );
}

/// 編集内容の破棄の確認（D-09）。鉛筆のアイコン、題名「変更を保存せずに戻りますか？」、
/// 本文「入力した内容は失われます。」、ボタン「保存せずに戻る」（枠線）「編集を続ける」
/// （主ボタン）。「保存せずに戻る」なら `true` で閉じる。外を押したとき・端末の戻るでは
/// `false`（とどまる）。
///
/// デザイン案: docs/2-basic-design/design/DialogsUser.dc.html（D-09）
class DiscardChangesDialog extends StatelessWidget {
  const DiscardChangesDialog({super.key});

  static const discardKey = Key('discardChanges.discard');
  static const keepEditingKey = Key('discardChanges.keepEditing');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppDialog(
      tone: AppDialogTone.discard,
      icon: AppIconGlyph.pencil,
      title: l10n.discardChangesTitle,
      message: l10n.discardChangesMessage,
      confirmLabel: l10n.discardChangesConfirm,
      cancelLabel: l10n.discardChangesCancel,
      confirmKey: discardKey,
      cancelKey: keepEditingKey,
    );
  }
}
