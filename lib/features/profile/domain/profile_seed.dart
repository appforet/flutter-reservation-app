import 'package:reservation_app/core/text/rule_text.dart';
import 'package:reservation_app/features/auth/domain/guest_name.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';

/// 姓・名の長さの上限（UTF-16 の単位。セキュリティルールの `size()` と同じ。要件 21）。
const maxProfileNameLength = 20;

/// お試しのお客さんと、入力が手元にないときの姓（要件 10・27）。
const guestLastName = 'ゲスト';

final _guestDisplayName = RegExp(
  '^${RegExp.escape(guestNamePrefix)}([A-Z0-9]{4})\$',
);

/// アカウント登録の入力がないときに、ログインしたアカウントから作るプロフィールの項目
/// （要件 10・27）。
///
/// - 匿名のアカウントで、表示名が「ゲスト-」と英大文字・数字 4 桁の形（例: `ゲスト-A1B2`）
///   のときは、姓「ゲスト」・名はその 4 桁（お試しのお客さん）。
/// - それ以外（この Spec より前に作ったアカウント、形の違う匿名のアカウント）は、姓は
///   表示名の前後の空白を除いたものの先頭 20 文字（空・ないときは「ゲスト」）、名は空。
///   セキュリティルールの `isText` に拒まれないよう、表示を崩す文字（向きを変える文字・
///   制御文字）は先に除き、空に見える文字だけになったときも「ゲスト」にする（PR #139 の
///   レビュー。前の登録の画面は、これらの文字を拒んでいなかった）。
///
/// セイ・メイ・電話番号・生年月日・お身体については空にする。
ProfileFields profileSeedOf({
  required bool isAnonymous,
  required String? displayName,
}) {
  if (isAnonymous && displayName != null) {
    final match = _guestDisplayName.firstMatch(displayName);
    if (match != null) {
      return ProfileFields(lastName: guestLastName, firstName: match[1]!);
    }
  }
  final visible = (displayName ?? '').replaceAll(disruptiveCharacters, '');
  final name = _truncate(visible.trim(), maxProfileNameLength);
  return ProfileFields(lastName: isBlankText(name) ? guestLastName : name);
}

/// [text] を、UTF-16 の単位で [maxLength] までに切り詰める（サロゲートペアの途中では切らない）。
String _truncate(String text, int maxLength) {
  if (text.length <= maxLength) return text;
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    if (buffer.length + char.length > maxLength) break;
    buffer.write(char);
  }
  return buffer.toString();
}
