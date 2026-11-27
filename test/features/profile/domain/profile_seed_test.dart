import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/profile/domain/profile_seed.dart';

void main() {
  group('お試しのお客さん（要件 10）', () {
    test('匿名で表示名が「ゲスト-A1B2」なら、姓「ゲスト」・名「A1B2」で作り、ほかは空', () {
      final fields = profileSeedOf(isAnonymous: true, displayName: 'ゲスト-A1B2');

      expect(fields, const ProfileFields(lastName: 'ゲスト', firstName: 'A1B2'));
      expect(fields.fullName, 'ゲスト　A1B2');
      expect(fields.birthDate, isNull);
    });

    for (final displayName in [
      'ゲスト-a1b2',
      'ゲスト-A1B',
      'ゲスト-A1B2C',
      'ゲストA1B2',
      'お客-A1B2',
    ]) {
      test('匿名でも、表示名「$displayName」は形が違うので、入力が手元にないときの作り方', () {
        expect(
          profileSeedOf(isAnonymous: true, displayName: displayName),
          ProfileFields(lastName: displayName),
        );
      });
    }

    test('匿名で表示名がないときは、姓「ゲスト」・名は空', () {
      expect(
        profileSeedOf(isAnonymous: true, displayName: null),
        const ProfileFields(lastName: 'ゲスト'),
      );
    });

    test('匿名でないアカウントの「ゲスト-A1B2」は、入力が手元にないときの作り方', () {
      expect(
        profileSeedOf(isAnonymous: false, displayName: 'ゲスト-A1B2'),
        const ProfileFields(lastName: 'ゲスト-A1B2'),
      );
    });
  });

  group('入力が手元にないとき（要件 27）', () {
    test('姓は表示名の前後の空白を除いたもの、名は空', () {
      expect(
        profileSeedOf(isAnonymous: false, displayName: '　山田 花子 '),
        const ProfileFields(lastName: '山田 花子'),
      );
    });

    test('21 文字以上の表示名は、先頭の 20 文字で切る', () {
      final name = 'あ' * 19 + 'いう';

      expect(
        profileSeedOf(isAnonymous: false, displayName: name).lastName,
        'あ' * 19 + 'い',
      );
    });

    test('20 文字ちょうどの表示名は切らない', () {
      final name = 'あ' * 20;

      expect(
        profileSeedOf(isAnonymous: false, displayName: name).lastName,
        name,
      );
    });

    test('サロゲートペアの途中では切らない（UTF-16 の単位で 20 まで）', () {
      // 「𠮷」は UTF-16 で 2 単位。19 単位のあとに続くと 21 単位になるので、入れない。
      final name = 'あ' * 19 + '𠮷';

      expect(
        profileSeedOf(isAnonymous: false, displayName: name).lastName,
        'あ' * 19,
      );
    });

    test('表示を崩す文字（向きを変える文字・制御文字）は除く（ルールの isText に合わせる）', () {
      expect(
        profileSeedOf(
          isAnonymous: false,
          displayName: '山田\u200F花子\u202E',
        ).lastName,
        '山田花子',
      );
      expect(
        profileSeedOf(isAnonymous: false, displayName: '山田\n花子').lastName,
        '山田花子',
      );
    });

    test('除いたあとに 20 文字を超えるときは、除いたあとの文字で数える', () {
      final name = '\u200E' * 5 + 'あ' * 20;

      expect(
        profileSeedOf(isAnonymous: false, displayName: name).lastName,
        'あ' * 20,
      );
    });

    for (final displayName in [
      '\u200B\u200B',
      '\u200E\u3000\u200F',
      '\uFEFF',
    ]) {
      test(
        '空に見える文字だけの表示名（${_codePoints(displayName)}）は、姓「ゲスト」',
        () {
          expect(
            profileSeedOf(isAnonymous: false, displayName: displayName),
            const ProfileFields(lastName: 'ゲスト'),
          );
        },
      );
    }

    for (final displayName in [null, '', ' 　 ']) {
      test('表示名が「$displayName」のときは、姓「ゲスト」', () {
        expect(
          profileSeedOf(isAnonymous: false, displayName: displayName),
          const ProfileFields(lastName: 'ゲスト'),
        );
      });
    }
  });
}

/// テストの名前に出す、[text] の符号位置（例: `U+200B U+200B`）。
String _codePoints(String text) => [
  for (final rune in text.runes)
    'U+${rune.toRadixString(16).toUpperCase().padLeft(4, '0')}',
].join(' ');
