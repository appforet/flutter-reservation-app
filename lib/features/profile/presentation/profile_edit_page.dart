import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/clock/clock.dart';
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
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/profile/application/signed_in_customer_profile_provider.dart';
import 'package:reservation_app/features/profile/data/profile_repository.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/profile/domain/profile_draft.dart';
import 'package:reservation_app/features/profile/domain/profile_input.dart';
import 'package:reservation_app/features/profile/presentation/profile_saver.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// プロフィール編集の画面の Key（文言の変更で壊れないもの）。
abstract final class ProfileEditKeys {
  static const email = Key('profileEdit.email');
  static const birthDateClear = Key('profileEdit.birthDateClear');
  static const save = Key('profileEdit.save');
  static const saving = Key('profileEdit.saving');

  /// [field] の入力欄。
  static Key field(ProfileDraftField field) =>
      ValueKey('profileEdit.field:${field.name}');
}

/// プロフィール編集（`/mypage/profile`、#134 要件 35〜42、ユーザーストーリー 2・4・5）。
///
/// 姓・名・セイ・メイ・電話番号・メールアドレス（読むだけ）・生年月日・お身体について
/// （任意）と「保存する」を並べる。
///
/// - 開いたときは、今のプロフィールの値を入れて出す。一度入れた値は、編集のあいだに
///   プロフィールが変わっても上書きしない（#134 要件 37）。読み込み中・読めないとき
///   （作ったあとにドキュメントがなくなったときを含む）は、進行表示とエラーと「再試行」。
/// - 「保存する」は、必須の欄が埋まるまで押せない。押したときに確かめ、合わない欄の下に
///   エラーの文を出して最初の欄にフォーカスと表示を移す（#134 要件 19・20）。
/// - 変更がなければ、書き込まずにマイページに戻る。保存できたら、マイページに戻って
///   「保存しました」と出す。保存の処理中は、入力と戻るを止める（#134 要件 39・40）。
/// - 保存の失敗は、画面にとどまって通知を出す（認証の失効なら D-11。#134 要件 41）。
/// - 入力が開いたときの値から変わっていれば、上部のバーの戻る・端末の戻る・下のタブで
///   離れる前に D-09 を出す（#134 要件 42）。Web 版のブラウザの戻るなどでは出さない。
///
/// デザイン案: docs/design/ProfileEdit.dc.html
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

/// ひらがなをカタカナに変える欄（#134 要件 22）。打つたびには変えず、欄からフォーカスが
/// 外れたときと、「保存する」を押したときに変える（日本語の入力によっては、変換の途中を
/// 知らせないので、打つたびに書き換えると入力が乱れる。PR #141 のレビュー）。
const List<ProfileDraftField> _kanaFields = [
  ProfileDraftField.lastNameKana,
  ProfileDraftField.firstNameKana,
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

  /// 開いたときの値（変わったかを比べる元）。最初の読み込みまでは `null`。
  ProfileDraft? _initial;

  /// [_initial] の元にした、保存済みのプロフィールの項目（変更がないかを比べる元）。
  ProfileFields? _initialFields;

  JstDate? _birthDate;

  /// 「保存する」を押したときに見つかった、欄ごとの誤り。
  Map<ProfileDraftField, ProfileFieldError> _errors = const {};

  /// 保存できて、マイページに戻っているところか（もう確かめずに離れる）。
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    for (final MapEntry(key: field, value: controller)
        in _controllers.entries) {
      controller.addListener(() => _onTextChanged(field));
    }
    for (final field in _kanaFields) {
      final node = _focusNodes[field]!;
      node.addListener(() {
        if (!node.hasFocus) _convertKana(field);
      });
    }
    // 届いた値の反映は、描画（build）ではなく、届いたときに行う。最初の 1 回だけ。
    ref.listenManual(signedInCustomerProfileProvider, (_, next) {
      if (_initial != null) return;
      if (next case AsyncData(:final value)) _seed(value.fields);
    }, fireImmediately: true);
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

  void _seed(ProfileFields fields) {
    final draft = ProfileDraft.fromFields(fields);
    _initialFields = fields;
    _initial = draft;
    _controllers[ProfileDraftField.lastName]!.text = draft.lastName;
    _controllers[ProfileDraftField.firstName]!.text = draft.firstName;
    _controllers[ProfileDraftField.lastNameKana]!.text = draft.lastNameKana;
    _controllers[ProfileDraftField.firstNameKana]!.text = draft.firstNameKana;
    _controllers[ProfileDraftField.phoneNumber]!.text = draft.phoneNumber;
    _controllers[ProfileDraftField.bodyNote]!.text = draft.bodyNote;
    _setBirthDate(draft.birthDate);
  }

  /// [field] の欄のひらがなを、カタカナに変える（#134 要件 22）。
  void _convertKana(ProfileDraftField field) {
    final controller = _controllers[field]!;
    final converted = hiraganaToKatakana(controller.text);
    if (converted == controller.text) return;
    // 変えても文字数は同じなので、カーソルの位置はそのまま使える。
    controller.value = controller.value.copyWith(
      text: converted,
      composing: TextRange.empty,
    );
  }

  void _onTextChanged(ProfileDraftField field) {
    setState(() {
      // 直した欄のエラーは消す（もう一度「保存する」を押したときに確かめ直す）。
      if (_errors.containsKey(field)) _errors = {..._errors}..remove(field);
    });
  }

  void _setBirthDate(JstDate? date) {
    setState(() {
      _birthDate = date;
      if (_errors.containsKey(ProfileDraftField.birthDate)) {
        _errors = {..._errors}..remove(ProfileDraftField.birthDate);
      }
    });
  }

  /// 生年月日の欄に出す文（「1980/04/12」の形。#134 要件 24）。
  String _birthDateTextOf(AppLocalizations l10n, JstDate? date) => date == null
      ? ''
      : l10n.profileBirthDateValue(
          date.year.toString().padLeft(4, '0'),
          date.month.toString().padLeft(2, '0'),
          date.day.toString().padLeft(2, '0'),
        );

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

  /// 入力が、開いたときの値から変わっているか（D-09 を出すか）。
  ///
  /// 保存のときと同じく、保存する値（前後の空白を除き、カタカナに変え、電話番号を数字
  /// だけにしたもの）で比べる。電話番号にハイフンを足しただけなら、変えていない
  /// （PR #141 のレビュー）。確かめに通らない入力は、元の値と違えば変えたものとする。
  bool get _changed {
    final initial = _initial;
    if (initial == null) return false;
    final draft = _draft;
    if (draft == initial) return false;
    final fields = draft.check(now: ref.read(clockProvider).now()).fields;
    return fields == null || fields != _initialFields;
  }

  bool get _saving => ref.read(profileSaverProvider).isLoading;

  /// 離れてよいか（#134 要件 40・42）。保存の処理中は離れない。入力が変わっていれば
  /// D-09 を出し、「保存せずに戻る」なら離れてよい。
  Future<bool> _confirmLeave() async {
    if (_leaving) return true;
    if (_saving) return false;
    if (!_changed) return true;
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
    _kanaFields.forEach(_convertKana);
    final result = _draft.check(now: ref.read(clockProvider).now());
    final fields = result.fields;
    if (fields == null) {
      setState(() => _errors = result.errors);
      _showFirstError(result.errors.keys.first);
      return;
    }
    final router = GoRouter.of(context);
    if (fields == _initialFields) {
      // 変更がなければ、書き込まずに戻る（#134 要件 39）。
      _leaving = true;
      router.go(AppRoutes.mypage);
      return;
    }
    final uid = ref.read(signedInUidProvider);
    if (uid == null) {
      // ログアウトの途中など。何もしないと押しても何も起きないので、保存できなかった
      // ことを知らせる（行き先の振り分けが、このあと画面を移す。PR #141 のレビュー）。
      showWriteFailed(context);
      return;
    }
    // 保存の間に画面がなくなっても結果を知らせられるよう、先に取り出しておく。
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final onFailure = WriteFailureHandler.of(
      context,
      ref,
      signOut: ref.read(authServiceProvider).signOutAfterSessionExpired,
    );
    final saved = await ref
        .read(profileSaverProvider.notifier)
        .save(uid: uid, fields: fields);
    switch (saved) {
      case AsyncError(:final error):
        await onFailure(error);
      case AsyncData():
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
      case AsyncLoading() || null:
        break;
    }
  }

  /// 合わない欄のうち、最初の [field] にフォーカスを移し、見えるところまで動かす
  /// （#134 要件 20）。エラーの文を出したあとの位置で動かす。
  void _showFirstError(ProfileDraftField field) {
    _focusNodes[field]!.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final fieldContext = _fieldKeys[field]!.currentContext;
      if (!mounted || fieldContext == null) return;
      Scrollable.ensureVisible(
        fieldContext,
        alignment: 0.1,
        duration: const Duration(milliseconds: 200),
      );
    });
  }

  Future<void> _pickBirthDate() async {
    if (_saving) return;
    // 日付の選択は端末のタイムゾーンの DateTime で扱うので、日本時間の日付の年月日を
    // そのまま写す（時刻は使わない）。今日は、時計の日本時間の今日にする（#134 要件 24）。
    DateTime local(JstDate d) => DateTime(d.year, d.month, d.day);
    final today = birthDateLastOf(ref.read(clockProvider).now());
    final current = _birthDate;
    final initial = switch (current) {
      null => today,
      _ when current.isBefore(birthDateFirst) => birthDateFirst,
      _ when current.isAfter(today) => today,
      _ => current,
    };
    final picked = await showDatePicker(
      context: context,
      initialDate: local(initial),
      currentDate: local(today),
      firstDate: local(birthDateFirst),
      lastDate: local(today),
      // まだ選んでいないときは、年から選べるようにする。
      initialDatePickerMode: current == null
          ? DatePickerMode.year
          : DatePickerMode.day,
    );
    if (picked == null || !mounted) return;
    _setBirthDate(JstDate(picked.year, picked.month, picked.day));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final saving = ref.watch(profileSaverProvider).isLoading;
    final profile = ref.watch(signedInCustomerProfileProvider);
    final email = ref.watch(authUserProvider).value?.email;
    final emailText = email ?? l10n.profileEmailUnregistered;
    // 読むだけの欄の文は、描くたびに今の値にそろえる。
    if (_emailText.text != emailText) _emailText.text = emailText;
    final birthDateText = _birthDateTextOf(l10n, _birthDate);
    if (_birthDateText.text != birthDateText) {
      _birthDateText.text = birthDateText;
    }
    return LeaveGuard(
      check: _confirmLeave,
      child: PopScope(
        // 変わっていないときは、そのまま戻す。変わっているとき・保存の処理中は、
        // 確かめてから戻す（保存の処理中は戻さない）。
        canPop: !saving && !_changed,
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
          body: _initial == null
              ? AsyncSection(
                  value: profile,
                  onRetry: _retry,
                  // 値が届いた直後で、まだ反映していない間は、読み込み中のままにする。
                  data: (_) => const LoadingSection(),
                )
              : _form(
                  l10n,
                  saving: saving,
                  loadFailed: profile.hasError && !profile.isLoading,
                ),
        ),
      ),
    );
  }

  void _retry() => ref.invalidate(customerProfileProvider);

  /// 入力欄と「保存する」。[loadFailed] なら、いちばん上にエラーと「再試行」を出す。
  Widget _form(
    AppLocalizations l10n, {
    required bool saving,
    required bool loadFailed,
  }) {
    final enabled = !saving;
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
      errorText: _errorTextOf(l10n, field, _errors[field]),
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
          if (loadFailed) LoadFailedSection(onRetry: _retry),
          _Pair(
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
          _Pair(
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
            errorText: _errorTextOf(
              l10n,
              ProfileDraftField.birthDate,
              _errors[ProfileDraftField.birthDate],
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
            errorText: _errorTextOf(
              l10n,
              ProfileDraftField.bodyNote,
              _errors[ProfileDraftField.bodyNote],
            ),
          ),
          AppPrimaryButton(
            key: ProfileEditKeys.save,
            label: l10n.saveButton,
            busy: saving,
            busyKey: ProfileEditKeys.saving,
            onPressed: saving || !_draft.requiredFilled
                ? null
                : () => unawaited(_save()),
          ),
          // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
          const SnackBarInsetSpacer(),
        ],
      ),
    );
  }

  /// [field] の欄の誤り [error] の文。同じ誤りでも、欄ごとに文が違う（セイ・メイは、
  /// 長すぎるときも「全角カタカナで入力してください」。#134 要件 21〜25）。
  String? _errorTextOf(
    AppLocalizations l10n,
    ProfileDraftField field,
    ProfileFieldError? error,
  ) => switch ((field, error)) {
    (_, null) => null,
    (_, ProfileFieldError.empty) => l10n.profileFieldRequired,
    (ProfileDraftField.lastNameKana || ProfileDraftField.firstNameKana, _) =>
      l10n.profileKanaError,
    (ProfileDraftField.phoneNumber, _) => l10n.profilePhoneNumberError,
    (ProfileDraftField.birthDate, _) => l10n.profileBirthDateOutOfRange,
    (ProfileDraftField.bodyNote, _) => l10n.profileBodyNoteTooLong,
    (_, ProfileFieldError.invalidCharacter) => l10n.profileNameInvalidCharacter,
    (ProfileDraftField.lastName || ProfileDraftField.firstName, _) =>
      l10n.profileNameTooLong,
  };
}

/// 1 行の入力欄。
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
    keyboardType: keyboardType,
    autofillHints: autofillHints,
    textInputAction: textInputAction,
  );
}

/// 2 つの欄を横に並べる（姓と名、セイとメイ）。
class _Pair extends StatelessWidget {
  const _Pair({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: ProfileEditSizes.nameColumnGap,
    children: [
      Expanded(child: first),
      Expanded(child: second),
    ],
  );
}

/// 編集内容の破棄の確認（D-09）。鉛筆のアイコン、題名「変更を保存せずに戻りますか？」、
/// 本文「入力した内容は失われます。」、ボタン「保存せずに戻る」（枠線）「編集を続ける」
/// （主ボタン）。「保存せずに戻る」なら `true` で閉じる。外を押したとき・端末の戻るでは
/// `false`（とどまる）。
///
/// デザイン案: docs/design/DialogsUser.dc.html（D-09）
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
