import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/profile/domain/profile_draft.dart';
import 'package:reservation_app/features/profile/domain/profile_input.dart';

import '../../../support/fixed_clock.dart';

void main() {
  // 日本時間 2026-11-12（木）9:00。
  final now = FixedClock(DateTime.parse('2026-11-12T09:00:00+09:00')).now();

  const filled = ProfileDraft(
    lastName: '山田',
    firstName: '花子',
    lastNameKana: 'ヤマダ',
    firstNameKana: 'ハナコ',
    phoneNumber: '09012345678',
  );

  group('requiredFilled（#134 要件 19）', () {
    test('姓・名・セイ・メイ・電話番号がすべて埋まっていれば true', () {
      expect(filled.requiredFilled, isTrue);
    });

    test('お試しのお客さんのプロフィール（セイ・メイ・電話番号が空）では false', () {
      final draft = ProfileDraft.fromFields(
        const ProfileFields(lastName: 'ゲスト', firstName: 'A1B2'),
      );
      expect(draft.requiredFilled, isFalse);
    });

    test('空白だけの欄は埋まっていない', () {
      expect(filled.copyWith(firstName: '　').requiredFilled, isFalse);
    });
  });

  group('check（押したときの確かめ。#134 要件 20〜25）', () {
    test('通れば、保存する値にする（前後の空白を除き、ひらがなはカタカナ、電話番号は数字だけ）', () {
      final result = const ProfileDraft(
        lastName: ' 山田 ',
        firstName: '花子　',
        lastNameKana: 'やまだ',
        firstNameKana: 'はなこ',
        phoneNumber: '090-1234-5678',
        birthDate: JstDate(1980, 4, 12),
        bodyNote: '腰痛あり',
      ).check(now: now);
      expect(result.errors, isEmpty);
      expect(
        result.fields,
        const ProfileFields(
          lastName: '山田',
          firstName: '花子',
          lastNameKana: 'ヤマダ',
          firstNameKana: 'ハナコ',
          phoneNumber: '09012345678',
          birthDate: JstDate(1980, 4, 12),
          bodyNote: '腰痛あり',
        ),
      );
    });

    test('合わない欄があれば、欄の並びの順に誤りを返し、保存する値は返さない', () {
      final result = filled
          .copyWith(
            lastName: 'あ' * 21,
            firstNameKana: 'Hanako',
            phoneNumber: '1234',
            birthDate: const JstDate(2026, 11, 13),
          )
          .check(now: now);
      expect(result.fields, isNull);
      expect(result.errors.entries.map((e) => (e.key, e.value)), [
        (ProfileDraftField.lastName, ProfileFieldError.tooLong),
        (ProfileDraftField.firstNameKana, ProfileFieldError.notKatakana),
        (ProfileDraftField.phoneNumber, ProfileFieldError.invalidPhoneNumber),
        (ProfileDraftField.birthDate, ProfileFieldError.outOfRange),
      ]);
    });
  });
}
