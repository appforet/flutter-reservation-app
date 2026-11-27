import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/profile/domain/profile_input.dart';

import '../../../support/fixed_clock.dart';

void main() {
  group('validateProfileName（姓・名。#134 要件 21）', () {
    test('前後の空白を除いて 1〜20 文字なら通す', () {
      expect(validateProfileName('山'), isNull);
      expect(validateProfileName('　${'あ' * 20} '), isNull);
    });

    test('21 文字は長すぎる。文字数は UTF-16 の単位で数える', () {
      expect(validateProfileName('あ' * 21), ProfileFieldError.tooLong);
      // 𠮷 は UTF-16 で 2 単位。10 個で 20 単位、11 個で 22 単位。
      expect(validateProfileName('𠮷' * 10), isNull);
      expect(validateProfileName('𠮷' * 10 + 'あ'), ProfileFieldError.tooLong);
    });

    test('ルールの isText に合わせ、空に見える文字だけは空、表示を崩す文字は使えない', () {
      expect(validateProfileName('\u200B'), ProfileFieldError.empty);
      expect(
        validateProfileName('山\u202E田'),
        ProfileFieldError.invalidCharacter,
      );
    });
  });

  group('hiraganaToKatakana（セイ・メイ。#134 要件 22）', () {
    test('ひらがなをカタカナに変え、ほかの文字はそのままにする', () {
      expect(hiraganaToKatakana('やまだ はなこー'), 'ヤマダ ハナコー');
      expect(hiraganaToKatakana('ぁゔゕゖ'), 'ァヴヵヶ');
      expect(hiraganaToKatakana('ヤマダ山田abc'), 'ヤマダ山田abc');
    });
  });

  group('validateProfileKana（セイ・メイ。#134 要件 22）', () {
    test('全角カタカナと長音だけで 1〜20 文字なら通す（前後の空白は除く）', () {
      expect(validateProfileKana('ヤマダ'), isNull);
      expect(validateProfileKana(' ァヴヵヶー${'ア' * 15}　'), isNull);
    });

    test('空・21 文字・カタカナと長音のほかの文字は通さない', () {
      expect(validateProfileKana('　'), ProfileFieldError.empty);
      expect(validateProfileKana('ア' * 21), ProfileFieldError.tooLong);
      for (final text in ['やまだ', 'ﾔﾏﾀﾞ', 'ヤマ ダ', 'ヤマダ1', '山田', 'ヤマ・ダ']) {
        expect(
          validateProfileKana(text),
          ProfileFieldError.notKatakana,
          reason: text,
        );
      }
    });
  });

  group('normalizePhoneNumber（電話番号。#134 要件 23）', () {
    test('半角・全角の数字とハイフンを、数字だけにする。0 で始まる 10・11 桁なら通す', () {
      expect(normalizePhoneNumber('09012345678'), '09012345678');
      expect(normalizePhoneNumber('090-1234-5678'), '09012345678');
      expect(normalizePhoneNumber('０９０－１２３４－５６７８'), '09012345678');
      expect(normalizePhoneNumber(' 03-1234-5678 '), '0312345678');
    });

    test('0 で始まらない・9 桁・12 桁・数字とハイフンのほかの文字は通さない', () {
      for (final text in [
        '9012345678',
        '012345678',
        '090123456789',
        '090 1234 5678',
        '090(1234)5678',
        '+819012345678',
        '',
        '---',
      ]) {
        expect(normalizePhoneNumber(text), isNull, reason: text);
      }
    });
  });

  group('生年月日（#134 要件 24）', () {
    // 日本時間 2026-11-12（木）9:00。
    final clock = FixedClock(DateTime.parse('2026-11-12T09:00:00+09:00'));

    test('1900/01/01 から今日まで選べる。1899/12/31 と明日は選べない', () {
      final now = clock.now();
      expect(birthDateFirst, const JstDate(1900, 1, 1));
      expect(birthDateLastOf(now), const JstDate(2026, 11, 12));
      expect(validateBirthDate(const JstDate(1900, 1, 1), now: now), isNull);
      expect(validateBirthDate(const JstDate(2026, 11, 12), now: now), isNull);
      expect(validateBirthDate(null, now: now), isNull, reason: '任意');
      expect(
        validateBirthDate(const JstDate(1899, 12, 31), now: now),
        ProfileFieldError.outOfRange,
      );
      expect(
        validateBirthDate(const JstDate(2026, 11, 13), now: now),
        ProfileFieldError.outOfRange,
      );
    });

    test('今日は日本時間で決める（日本時間の 0 時の前後）', () {
      // 日本時間 11/12 23:59:59 は、UTC では 11/12 14:59:59。
      clock.current = DateTime.utc(2026, 11, 12, 14, 59, 59);
      expect(birthDateLastOf(clock.now()), const JstDate(2026, 11, 12));
      expect(
        validateBirthDate(const JstDate(2026, 11, 13), now: clock.now()),
        ProfileFieldError.outOfRange,
      );
      // 日本時間 11/13 0:00 は、UTC ではまだ 11/12 15:00。
      clock.current = DateTime.utc(2026, 11, 12, 15);
      expect(birthDateLastOf(clock.now()), const JstDate(2026, 11, 13));
      expect(
        validateBirthDate(const JstDate(2026, 11, 13), now: clock.now()),
        isNull,
      );
    });
  });

  group('validateBodyNote（お身体について。#134 要件 25）', () {
    test('500 文字まで通す。文字数は UTF-16 の単位で数える', () {
      expect(validateBodyNote(''), isNull);
      expect(validateBodyNote('あ\n' * 250), isNull);
      expect(validateBodyNote('あ' * 501), ProfileFieldError.tooLong);
      expect(validateBodyNote('𠮷' * 250 + 'あ'), ProfileFieldError.tooLong);
    });
  });
}
