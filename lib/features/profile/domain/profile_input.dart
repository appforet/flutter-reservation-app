/// プロフィールの入力の決まり（#134 要件 19〜25。アカウント登録とプロフィール編集で同じ）。
library;

import 'package:reservation_app/core/text/rule_text.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/profile/domain/profile_seed.dart';

/// 入力の誤り。
enum ProfileFieldError {
  /// 空（必須）。
  empty,

  /// 長すぎる。
  tooLong,

  /// 表示を崩す文字（改行・タブなどの制御文字、文字の並びの向きを変える文字）を含む。
  invalidCharacter,

  /// 全角カタカナと長音（ー）のほかの文字を含む（セイ・メイ）。
  notKatakana,

  /// 電話番号の形が違う。
  invalidPhoneNumber,

  /// 選べる範囲の外の日付（生年月日）。
  outOfRange,
}

/// 姓・名 [name] を確かめる。通れば `null`（#134 要件 21）。
///
/// 前後の空白を除いたものを、セキュリティルールの `size()` と同じ UTF-16 の単位で数える。
/// ルールの `isText` と同じく、空に見える文字だけのものは空とし、表示を崩す文字は
/// 受け付けない（アプリのほうが緩いと、保存がルールに拒まれ、認証の失効として
/// 扱われてしまう）。
ProfileFieldError? validateProfileName(String name) {
  final trimmed = name.trim();
  if (isBlankText(trimmed)) return ProfileFieldError.empty;
  if (trimmed.length > maxProfileNameLength) return ProfileFieldError.tooLong;
  if (hasDisruptiveCharacter(trimmed)) {
    return ProfileFieldError.invalidCharacter;
  }
  return null;
}

/// セイ・メイ [kana] を確かめる。通れば `null`（#134 要件 22）。
///
/// 前後の空白を除いたものが、全角カタカナ（U+30A1〜U+30F6）と長音（ー）だけで
/// 1〜20 文字なら通す。ルールの `isKanaOrEmpty` と同じ文字の範囲にする。
/// ひらがなは、確かめる前に [hiraganaToKatakana] で変えておく。
ProfileFieldError? validateProfileKana(String kana) {
  final trimmed = kana.trim();
  if (trimmed.isEmpty) return ProfileFieldError.empty;
  if (trimmed.length > maxProfileNameLength) return ProfileFieldError.tooLong;
  if (!_katakana.hasMatch(trimmed)) return ProfileFieldError.notKatakana;
  return null;
}

final _katakana = RegExp(r'^[\u30A1-\u30F6\u30FC]+$');

/// ひらがな（U+3041〜U+3096）を、同じ音のカタカナ（U+30A1〜U+30F6）に変える
/// （#134 要件 22）。ほかの文字はそのままにする。
///
/// どちらも UTF-16 の 1 単位なので、変えても文字数とカーソルの位置は変わらない。
String hiraganaToKatakana(String text) => String.fromCharCodes(
  text.codeUnits.map(
    (unit) => unit >= _hiraganaFirst && unit <= _hiraganaLast
        ? unit + _katakanaOffset
        : unit,
  ),
);

const _hiraganaFirst = 0x3041;
const _hiraganaLast = 0x3096;
const _katakanaOffset = 0x60;

/// 電話番号の入力 [text] を、数字だけの電話番号にする。通らなければ `null`
/// （#134 要件 23）。
///
/// 前後の空白は除き、半角・全角の数字とハイフンだけを受け付ける。全角の数字は半角に
/// 変え、ハイフンは除く。0 で始まる 10 桁か 11 桁なら通す（ルールの
/// `0[0-9]{9,10}` と同じ）。ハイフンは、半角（-）・全角（－）と、日本語の入力で
/// 出やすいもの（‐ U+2010・− U+2212）を受け付ける。
String? normalizePhoneNumber(String text) {
  final trimmed = text.trim();
  if (!_phoneCharacters.hasMatch(trimmed)) return null;
  final digits = String.fromCharCodes(
    trimmed.codeUnits
        .where(_isDigit)
        .map((unit) => unit >= _fullWidthZero ? unit - _fullWidthOffset : unit),
  );
  return _phoneNumber.hasMatch(digits) ? digits : null;
}

final _phoneCharacters = RegExp(r'^[0-9０-９\-－‐−]+$');
final _phoneNumber = RegExp(r'^0[0-9]{9,10}$');
const _fullWidthZero = 0xFF10;
const int _fullWidthOffset = 0xFF10 - 0x30;

bool _isDigit(int unit) =>
    (unit >= 0x30 && unit <= 0x39) ||
    (unit >= _fullWidthZero && unit <= _fullWidthZero + 9);

/// 生年月日に選べるいちばん前の日（#134 要件 24。ルールの `1900-01-01` 以降と同じ）。
const birthDateFirst = JstDate(1900, 1, 1);

/// 生年月日に選べるいちばんあとの日。日本時間の今日（[now] の時刻の日本時間での日付）。
///
/// 「今日まで」はアプリだけで確かめる（ルールは確かめない。#134 要件 24）。
JstDate birthDateLastOf(DateTime now) => JstDate.fromInstant(now);

/// 生年月日 [date] を確かめる。通れば `null`（#134 要件 24）。任意なので、`null` は通す。
ProfileFieldError? validateBirthDate(JstDate? date, {required DateTime now}) {
  if (date == null) return null;
  if (date.isBefore(birthDateFirst) || date.isAfter(birthDateLastOf(now))) {
    return ProfileFieldError.outOfRange;
  }
  return null;
}

/// お身体についての長さの上限（UTF-16 の単位。ルールの `size()` と同じ。#134 要件 25）。
const maxBodyNoteLength = 500;

/// お身体について [note] を確かめる。通れば `null`（#134 要件 25）。任意で、複数行でよい。
ProfileFieldError? validateBodyNote(String note) =>
    note.length > maxBodyNoteLength ? ProfileFieldError.tooLong : null;
