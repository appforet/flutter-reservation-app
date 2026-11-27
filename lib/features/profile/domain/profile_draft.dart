import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/profile/domain/profile_input.dart';

part 'profile_draft.freezed.dart';

/// 入力欄。画面の上からの並びの順（デザイン案の ProfileEdit・SignUp。メールアドレスと
/// パスワードは、ここには含めない）。
enum ProfileDraftField {
  lastName,
  firstName,
  lastNameKana,
  firstNameKana,
  phoneNumber,
  birthDate,
  bodyNote,
}

/// [ProfileDraft.check] の結果。通れば `fields` に保存する値、通らなければ `errors` に
/// 欄ごとの誤り（[ProfileDraftField] の並びの順）。
typedef ProfileCheck = ({
  ProfileFields? fields,
  Map<ProfileDraftField, ProfileFieldError> errors,
});

/// プロフィールの入力欄に入れている内容（確かめる前の値。#134 要件 19〜25）。
@freezed
abstract class ProfileDraft with _$ProfileDraft {
  const factory ProfileDraft({
    @Default('') String lastName,
    @Default('') String firstName,
    @Default('') String lastNameKana,
    @Default('') String firstNameKana,

    /// 電話番号の入力欄の文字列。
    @Default('') String phoneNumber,
    JstDate? birthDate,
    @Default('') String bodyNote,
  }) = _ProfileDraft;
  const ProfileDraft._();

  /// 保存済みのプロフィールの項目 [fields] を直すときの、最初の入力。
  factory ProfileDraft.fromFields(ProfileFields fields) => ProfileDraft(
    lastName: fields.lastName,
    firstName: fields.firstName,
    lastNameKana: fields.lastNameKana,
    firstNameKana: fields.firstNameKana,
    phoneNumber: fields.phoneNumber,
    birthDate: fields.birthDate,
    bodyNote: fields.bodyNote,
  );

  /// 必須の欄（姓・名・セイ・メイ・電話番号）がすべて埋まっているか（#134 要件 19）。
  /// 前後の空白だけの欄は埋まっていない。
  bool get requiredFilled => [
    lastName,
    firstName,
    lastNameKana,
    firstNameKana,
    phoneNumber,
  ].every((text) => text.trim().isNotEmpty);

  /// 「保存する」「登録する」を押したときの確かめ（#134 要件 20〜25）。[now] は今の時刻
  /// （生年月日の「今日」を日本時間で決める）。
  ///
  /// 保存する値は、姓・名・セイ・メイの前後の空白を除き、セイ・メイのひらがなを
  /// カタカナに変え、電話番号を数字だけにしたもの。
  ProfileCheck check({required DateTime now}) {
    final lastNameKana = hiraganaToKatakana(this.lastNameKana).trim();
    final firstNameKana = hiraganaToKatakana(this.firstNameKana).trim();
    final phoneNumber = normalizePhoneNumber(this.phoneNumber);
    final errors = <ProfileDraftField, ProfileFieldError>{};
    void add(ProfileDraftField field, ProfileFieldError? error) {
      if (error != null) errors[field] = error;
    }

    add(ProfileDraftField.lastName, validateProfileName(lastName));
    add(ProfileDraftField.firstName, validateProfileName(firstName));
    add(ProfileDraftField.lastNameKana, validateProfileKana(lastNameKana));
    add(ProfileDraftField.firstNameKana, validateProfileKana(firstNameKana));
    add(
      ProfileDraftField.phoneNumber,
      phoneNumber == null ? ProfileFieldError.invalidPhoneNumber : null,
    );
    add(ProfileDraftField.birthDate, validateBirthDate(birthDate, now: now));
    add(ProfileDraftField.bodyNote, validateBodyNote(bodyNote));
    if (errors.isNotEmpty || phoneNumber == null) {
      return (fields: null, errors: errors);
    }
    return (
      fields: ProfileFields(
        lastName: lastName.trim(),
        firstName: firstName.trim(),
        lastNameKana: lastNameKana,
        firstNameKana: firstNameKana,
        phoneNumber: phoneNumber,
        birthDate: birthDate,
        bodyNote: bodyNote,
      ),
      errors: errors,
    );
  }
}
