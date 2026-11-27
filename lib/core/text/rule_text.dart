/// セキュリティルールの `isText`（firestore.rules）と同じ、1 行の文字列の確かめ。
///
/// アプリの確かめをルールより緩くすると、画面では通るのに保存が拒否されて、原因の
/// 分からないエラーになる。ルールの正規表現を変えたときは、ここも同じにする。
library;

/// 表示を崩す文字（ルールの `disruptivePattern` と同じ文字）。
///
/// 制御文字（改行・タブを含む）、行区切り・段落区切り、文字の並びの向きを変える文字。
final disruptiveCharacters = RegExp(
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

/// [text] が、空に見える文字だけでできているか（空文字を含む。ルールの `blankPattern`）。
bool isBlankText(String text) => _blankPattern.hasMatch(text);

/// [text] が、表示を崩す文字を 1 つでも含むか（ルールの `disruptivePattern`）。
bool hasDisruptiveCharacter(String text) => disruptiveCharacters.hasMatch(text);
