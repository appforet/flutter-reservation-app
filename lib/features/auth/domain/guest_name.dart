import 'dart:math';

/// 匿名アカウントのお客さんのお名前の先頭（要件 9）。
const guestNamePrefix = 'ゲスト-';

const _guestNameCharacters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
const _guestNameLength = 4;

/// `ゲスト-` に英大文字・数字 4 桁を続けたお名前（例: `ゲスト-A1B2`）を作る。
String generateGuestName(Random random) {
  final suffix = List.generate(
    _guestNameLength,
    (_) => _guestNameCharacters[random.nextInt(_guestNameCharacters.length)],
  ).join();
  return '$guestNamePrefix$suffix';
}
