import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/profile_edit_sizes.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/profile/domain/profile_draft.dart';
import 'package:reservation_app/features/profile/domain/profile_input.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// プロフィールの入力欄の部品（プロフィール編集とアカウント登録で同じ。#134 要件 19〜25）。

/// ひらがなをカタカナに変える欄（#134 要件 22）。打つたびには変えず、欄からフォーカスが
/// 外れたときと、「保存する」「登録する」を押したときに変える（日本語の入力によっては、
/// 変換の途中を知らせないので、打つたびに書き換えると入力が乱れる。PR #141 のレビュー）。
const List<ProfileDraftField> profileKanaFields = [
  ProfileDraftField.lastNameKana,
  ProfileDraftField.firstNameKana,
];

/// [controller] の欄のひらがなを、カタカナに変える（#134 要件 22）。
void convertKanaIn(TextEditingController controller) {
  final converted = hiraganaToKatakana(controller.text);
  if (converted == controller.text) return;
  // 変えても文字数は同じなので、カーソルの位置はそのまま使える。
  controller.value = controller.value.copyWith(
    text: converted,
    composing: TextRange.empty,
  );
}

/// 生年月日の欄に出す文（「1980/04/12」の形。#134 要件 24）。
String profileBirthDateText(AppLocalizations l10n, JstDate? date) =>
    date == null
    ? ''
    : l10n.profileBirthDateValue(
        date.year.toString().padLeft(4, '0'),
        date.month.toString().padLeft(2, '0'),
        date.day.toString().padLeft(2, '0'),
      );

/// 生年月日のカレンダーを開き、選んだ日を返す。閉じたときは `null`（#134 要件 24）。
///
/// 選べるのは 1900/01/01 から [now] の日本時間の今日まで。[current] は今選んでいる日。
Future<JstDate?> pickProfileBirthDate(
  BuildContext context, {
  required DateTime now,
  required JstDate? current,
}) async {
  // 日付の選択は端末のタイムゾーンの DateTime で扱うので、日本時間の日付の年月日を
  // そのまま写す（時刻は使わない）。
  DateTime local(JstDate d) => DateTime(d.year, d.month, d.day);
  final today = birthDateLastOf(now);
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
  return picked == null ? null : JstDate(picked.year, picked.month, picked.day);
}

/// 合わない欄のうち最初の欄（[focusNode]・[fieldKey]）にフォーカスを移し、見える
/// ところまで動かす（#134 要件 20）。エラーの文を出したあとの位置で動かす。
void revealProfileField({
  required FocusNode focusNode,
  required GlobalKey fieldKey,
}) {
  focusNode.requestFocus();
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final fieldContext = fieldKey.currentContext;
    if (fieldContext == null || !fieldContext.mounted) return;
    Scrollable.ensureVisible(
      fieldContext,
      alignment: 0.1,
      duration: const Duration(milliseconds: 200),
    );
  });
}

/// [field] の欄の誤り [error] の文。同じ誤りでも、欄ごとに文が違う（セイ・メイは、
/// 長すぎるときも「全角カタカナで入力してください」。#134 要件 21〜25）。
String? profileFieldErrorText(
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

/// 2 つの欄を横に並べる（姓と名、セイとメイ）。
class ProfileFieldPair extends StatelessWidget {
  const ProfileFieldPair({
    required this.first,
    required this.second,
    super.key,
  });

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
