import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';

part 'menu_input.freezed.dart';

/// メニューの名前の最大の長さ（要件 54）。
const menuNameMaxLength = 30;

/// 選べる所要時間（分、要件 54）。セキュリティルールでも同じ値に限る。
const menuDurationOptions = [30, 60, 90, 120];

/// 保存するメニューの内容（入力を確かめたあとの値）。
@freezed
abstract class MenuInput with _$MenuInput {
  const factory MenuInput({
    required String name,
    required int durationMinutes,
    required int priceYen,
    required bool isPublished,

    /// 選んだ画像。`null` なら `imageKey` を書かない（既定の画像で表示する）。
    MenuImage? image,
  }) = _MenuInput;
}

/// メニューの追加・編集の画面で入力している内容。
@freezed
abstract class MenuDraft with _$MenuDraft {
  const factory MenuDraft({
    required bool isPublished,
    @Default('') String name,

    /// 選んだ所要時間（分）。選んでいなければ `null`。
    int? durationMinutes,

    /// 料金の入力欄の文字列。
    @Default('') String priceText,

    /// 選んだ画像（5 種類のどれか）。選んでいなければ `null`。
    MenuImage? image,

    /// 画像を選ばずには保存できないか。すでに `imageKey` を持つメニューは、
    /// 既定の画像（`imageKey` なし）に戻せない（#33 要件 21）。
    @Default(false) bool requiresImage,
  }) = _MenuDraft;
  const MenuDraft._();

  /// 保存済みのメニュー [menu] を編集するときの、最初の入力。
  ///
  /// アプリが知らない `imageKey` のときは、画像を選んでいない状態にする
  /// （知らない値のままでは保存できないので、5 種類から選び直してもらう）。
  factory MenuDraft.fromMenu(Menu menu) {
    final image = MenuImage.fromImageKey(menu.imageKey);
    return MenuDraft(
      name: menu.name,
      durationMinutes: menu.durationMinutes,
      priceText: '${menu.priceYen}',
      isPublished: menu.isPublished,
      image: image == MenuImage.fallback ? null : image,
      // 項目があれば、値が壊れていても（文字列でない・null）、選び直すまで保存させない。
      requiresImage: menu.hasStoredImageKey || menu.imageKey != null,
    );
  }

  /// 新しいメニューの最初の入力。公開中で、ほかは空。
  static const empty = MenuDraft(isPublished: true);

  /// 前後の空白を除いた名前。保存するのはこの値。
  String get trimmedName => name.trim();

  /// 保存したあとの入力。保存した値を、保存済みのメニューから作る入力
  /// （[MenuDraft.fromMenu]）と同じ形にしたもの（名前の前後の空白を除き、料金を
  /// 半角の数字にし、画像を付けたなら外せないようにする）。
  ///
  /// 画面が「編集中か」を、保存済みの内容と比べて決めるために使う。保存できる入力
  /// （[toInput] が `null` でない）のときだけ呼ぶ。
  MenuDraft get asSaved {
    final input = toInput()!;
    return copyWith(
      name: input.name,
      priceText: '${input.priceYen}',
      requiresImage: requiresImage || input.image != null,
    );
  }

  /// 保存する値。どれかの入力が正しくなければ `null`。
  MenuInput? toInput() {
    final priceYen = parseMenuPrice(priceText);
    final durationMinutes = this.durationMinutes;
    final image = this.image;
    if (validateMenuName(trimmedName) != null ||
        priceYen == null ||
        durationMinutes == null ||
        !menuDurationOptions.contains(durationMinutes) ||
        (requiresImage && image == null)) {
      return null;
    }
    return MenuInput(
      name: trimmedName,
      durationMinutes: durationMinutes,
      priceYen: priceYen,
      isPublished: isPublished,
      image: image,
    );
  }
}

/// メニューの名前の入力の誤り。
enum MenuNameError {
  /// 空（必須）。空白と見えない文字だけのものも空として扱う。
  empty,

  /// [menuNameMaxLength] を超える。
  tooLong,

  /// 表示を崩す文字（改行・タブなどの制御文字、文字の並びの向きを変える文字）を含む。
  invalidCharacter,
}

/// メニューの名前 [name] を確かめる。保存できれば `null`。
///
/// セキュリティルール（`firestore.rules` の `isText`）と同じ条件にする。アプリのほうが
/// 緩いと、画面では通るのに保存が拒否されて、原因の分からないエラーになる。
/// 長さはルールと同じ UTF-16 の単位（`String.length`）で数える。
MenuNameError? validateMenuName(String name) {
  if (_blankPattern.hasMatch(name)) return MenuNameError.empty;
  if (name.length > menuNameMaxLength) return MenuNameError.tooLong;
  if (_disruptivePattern.hasMatch(name)) return MenuNameError.invalidCharacter;
  return null;
}

/// 料金の入力欄に入れられる最大の桁数。
///
/// 要件 54 は上限を決めていないが、Web（JavaScript の数値）で整数を正確に扱えるのは
/// 2^53 未満までなので、それに収まる 15 桁までにする。
const menuPriceMaxDigits = 15;

/// 料金の入力 [text] を、円の整数にする。0 以上の整数でなければ `null`（要件 54）。
///
/// 前後の空白は無視し、全角の数字は半角に読み替える。符号・小数点・桁の区切りは
/// 受け付けない。
int? parseMenuPrice(String text) {
  final digits = text.trim().replaceAllMapped(
    _fullWidthDigit,
    (match) => String.fromCharCode(match[0]!.codeUnitAt(0) - 0xFF10 + 0x30),
  );
  if (digits.length > menuPriceMaxDigits || !_digits.hasMatch(digits)) {
    return null;
  }
  return int.parse(digits);
}

final _fullWidthDigit = RegExp('[０-９]');
final _digits = RegExp(r'^[0-9]+$');

/// 表示を崩す文字を 1 つでも含む文字列に一致する（ルールの `disruptivePattern` と同じ文字）。
final _disruptivePattern = RegExp(
  r'[\p{Cc}\u2028\u2029\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069]',
  unicode: true,
);

/// 空に見える文字だけの文字列（空文字を含む）に一致する（ルールの `blankPattern` と同じ文字）。
final _blankPattern = RegExp(
  r'^[\s\p{Z}\p{Cc}\p{Cf}\p{M}'
  r'\u00AD\u034F\u061C\u115F\u1160\u17B4\u17B5\u180B-\u180F'
  r'\u200B-\u200F\u202A-\u202E\u2060-\u206F\u3164'
  r'\uFE00-\uFE0F\uFEFF\uFFA0\uFFF0-\uFFF8'
  r'\u{1BCA0}-\u{1BCA3}\u{1D173}-\u{1D17A}\u{E0000}-\u{E0FFF}'
  r'\u2800\uFFFC'
  r']*$',
  unicode: true,
);
