import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';
import 'package:reservation_app/features/menu/domain/menu_input.dart';

void main() {
  group('validateMenuName（要件 54: 必須、30 文字まで）', () {
    test('空の名前はエラーになる', () {
      expect(validateMenuName(''), MenuNameError.empty);
    });

    test('30 文字ちょうどは保存できる', () {
      expect(validateMenuName('あ' * 30), isNull);
    });

    test('31 文字はエラーになる', () {
      expect(validateMenuName('あ' * 31), MenuNameError.tooLong);
    });

    // ここからは、セキュリティルールの isText と同じ条件にそろえるためのもの
    // （アプリのほうが緩いと、画面では通るのに保存が拒否される）。

    test('長さは UTF-16 の単位で数える（「𠮷」と絵文字は 1 文字が 2）', () {
      expect(validateMenuName('${'あ' * 28}𠮷'), isNull);
      expect(validateMenuName('${'あ' * 29}𠮷'), MenuNameError.tooLong);
      expect(validateMenuName('😀' * 15), isNull);
      expect(validateMenuName('😀' * 16), MenuNameError.tooLong);
    });

    test('空白と見えない文字だけの名前は、空として扱う', () {
      for (final blank in [
        ' ',
        '　',
        '\u200B',
        '\uFEFF',
        '\u3164',
        '\u2800',
        '\uFE0F',
        '\u0301',
        '\u00AD',
        '\uFFFC',
        '\u{E0001}',
        ' \u200B　\u200D',
      ]) {
        expect(validateMenuName(blank), MenuNameError.empty, reason: blank);
      }
    });

    test('見える文字と一緒なら、空白や結合文字を含んでもよい', () {
      expect(validateMenuName('肩・首 集中ケア'), isNull);
      expect(validateMenuName('か\u3099'), isNull);
      expect(validateMenuName('整体\u200D'), isNull);
    });

    test('表示を崩す文字（改行・タブ・向きを変える文字）を含む名前はエラーになる', () {
      for (final text in [
        '全身\n整体',
        '全身\t整体',
        '全身整体\r',
        '全身\u2028整体',
        '全身\u0085整体',
        '\u202E全身整体',
        '全身\u2066整体\u2069',
        '全身\u200F整体',
      ]) {
        expect(
          validateMenuName(text),
          MenuNameError.invalidCharacter,
          reason: text,
        );
      }
    });
  });

  group('parseMenuPrice（要件 54: 0 円以上の整数）', () {
    test('0 円は保存できる', () {
      expect(parseMenuPrice('0'), 0);
    });

    test('正の整数は、その値になる', () {
      expect(parseMenuPrice('6000'), 6000);
    });

    test('負の数は保存できない', () {
      expect(parseMenuPrice('-1'), isNull);
      expect(parseMenuPrice('-6000'), isNull);
    });

    test('小数は保存できない', () {
      expect(parseMenuPrice('6000.5'), isNull);
      expect(parseMenuPrice('0.0'), isNull);
    });

    test('空・数字以外・区切りの入った値は保存できない', () {
      for (final text in ['', ' ', 'abc', '6,000', '+6000', '1e3', '6000円']) {
        expect(parseMenuPrice(text), isNull, reason: text);
      }
    });

    test('全角の数字は、半角に読み替える（日本語入力のまま打ったとき）', () {
      expect(parseMenuPrice('６０００'), 6000);
    });

    test('前後の空白は無視する', () {
      expect(parseMenuPrice(' 6000 '), 6000);
    });

    test('Web でも正確に扱える桁（15 桁）を超える値は保存できない', () {
      expect(parseMenuPrice('9' * 15), 999999999999999);
      expect(parseMenuPrice('9' * 16), isNull);
    });
  });

  group('所要時間（要件 54）', () {
    test('選べるのは 30 分・60 分・90 分・120 分だけ', () {
      expect(menuDurationOptions, [30, 60, 90, 120]);
    });
  });

  group('MenuDraft', () {
    const valid = MenuDraft(
      name: '全身整体',
      durationMinutes: 60,
      priceText: '6000',
      isPublished: true,
      image: MenuImage.fullBody,
    );

    test('すべて正しければ、保存する値になる', () {
      expect(
        valid.toInput(),
        const MenuInput(
          name: '全身整体',
          durationMinutes: 60,
          priceYen: 6000,
          isPublished: true,
          image: MenuImage.fullBody,
        ),
      );
    });

    test('名前の前後の空白は除いて保存し、長さも除いたあとで数える', () {
      final draft = valid.copyWith(name: '  ${'あ' * 30}　');
      expect(draft.trimmedName, 'あ' * 30);
      expect(draft.toInput()?.name, 'あ' * 30);
    });

    test('名前・料金のどれかが正しくなければ、保存できない', () {
      expect(valid.copyWith(name: '').toInput(), isNull);
      expect(valid.copyWith(name: 'あ' * 31).toInput(), isNull);
      expect(valid.copyWith(priceText: '-1').toInput(), isNull);
      expect(valid.copyWith(priceText: '1.5').toInput(), isNull);
    });

    test('所要時間を選んでいない、または選択肢にない値なら、保存できない', () {
      expect(valid.copyWith(durationMinutes: null).toInput(), isNull);
      expect(valid.copyWith(durationMinutes: 45).toInput(), isNull);
      for (final minutes in menuDurationOptions) {
        expect(
          valid.copyWith(durationMinutes: minutes).toInput()?.durationMinutes,
          minutes,
        );
      }
    });

    test('新しいメニューは、名前・所要時間・料金が空で、公開中・画像なし', () {
      const empty = MenuDraft.empty;
      expect(empty.name, isEmpty);
      expect(empty.durationMinutes, isNull);
      expect(empty.priceText, isEmpty);
      expect(empty.isPublished, isTrue);
      expect(empty.image, isNull);
      expect(empty.toInput(), isNull);
    });

    test('画像を選ばなくても保存できる（imageKey を持たないメニューになる）', () {
      final input = valid.copyWith(image: null).toInput();
      expect(input, isNotNull);
      expect(input!.image, isNull);
    });

    group('fromMenu', () {
      const menu = Menu(
        id: 'm1',
        name: '肩・首集中ケア',
        durationMinutes: 30,
        priceYen: 3500,
        isPublished: false,
        imageKey: 'shoulder_neck',
      );

      test('保存済みのメニューの値を、入力欄の値にする', () {
        expect(
          MenuDraft.fromMenu(menu),
          const MenuDraft(
            name: '肩・首集中ケア',
            durationMinutes: 30,
            priceText: '3500',
            isPublished: false,
            image: MenuImage.shoulderNeck,
            requiresImage: true,
          ),
        );
      });

      test('画像を持つメニューは、画像を外して保存できない（#33 要件 21）', () {
        final draft = MenuDraft.fromMenu(menu);
        expect(draft.toInput(), isNotNull);
        expect(draft.copyWith(image: null).toInput(), isNull);
      });

      test('imageKey を持たないメニューは、画像を選ばずに保存できる', () {
        final draft = MenuDraft.fromMenu(menu.copyWith(imageKey: null));
        expect(draft.image, isNull);
        expect(draft.requiresImage, isFalse);
        expect(draft.toInput(), isNotNull);
      });

      test('imageKey の項目が文字列でない・null のメニューも、5 種類から選び直すまで保存できない', () {
        // 画像を選ばずに保存すると、壊れた値が残ってルールに拒否される（消すこともできない）。
        final draft = MenuDraft.fromMenu(
          menu.copyWith(imageKey: null, hasStoredImageKey: true),
        );
        expect(draft.image, isNull);
        expect(draft.requiresImage, isTrue);
        expect(draft.toInput(), isNull);
        expect(draft.copyWith(image: MenuImage.legs).toInput(), isNotNull);
      });

      test('アプリが知らない imageKey のメニューは、5 種類から選び直すまで保存できない', () {
        // 知らない値のまま書くと、ルールに拒否される（値は 5 つに限る）。
        final draft = MenuDraft.fromMenu(menu.copyWith(imageKey: 'neck'));
        expect(draft.image, isNull);
        expect(draft.toInput(), isNull);
        expect(draft.copyWith(image: MenuImage.legs).toInput(), isNotNull);
      });
    });
  });

  group('MenuDraft.asSaved', () {
    test('保存した値を、保存済みのメニューから作る入力（fromMenu）と同じ形にする', () {
      const draft = MenuDraft(
        name: '  全身整体　',
        durationMinutes: 60,
        priceText: '６０００',
        isPublished: false,
        image: MenuImage.legs,
      );
      final input = draft.toInput()!;
      final saved = Menu(
        id: 'm1',
        name: input.name,
        durationMinutes: input.durationMinutes,
        priceYen: input.priceYen,
        isPublished: input.isPublished,
        imageKey: input.image?.imageKey,
        hasStoredImageKey: input.image != null,
      );

      expect(draft.asSaved, MenuDraft.fromMenu(saved));
      expect(draft.asSaved.name, '全身整体');
      expect(draft.asSaved.priceText, '6000');
      // 画像を付けたので、これからは画像を外して保存できない。
      expect(draft.asSaved.requiresImage, isTrue);
    });

    test('画像を選ばずに保存したときは、画像なしのまま', () {
      const draft = MenuDraft(
        name: '全身整体',
        durationMinutes: 60,
        priceText: '6000',
        isPublished: true,
      );
      expect(draft.asSaved, draft);
    });
  });
}
