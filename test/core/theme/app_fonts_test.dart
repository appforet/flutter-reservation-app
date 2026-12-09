import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';

import '../../support/font_cmap.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('同梱のフォントのライセンスが、アプリのライセンスの一覧に出る', () async {
    AppFonts.registerLicenses();

    final entries = await LicenseRegistry.licenses.toList();
    String textOf(String font) => entries
        .where((entry) => entry.packages.contains(font))
        .expand((entry) => entry.paragraphs)
        .map((paragraph) => paragraph.text)
        .join('\n');

    for (final font in ['Zen Maru Gothic', 'Noto Sans JP']) {
      expect(textOf(font), contains('SIL OPEN FONT LICENSE Version 1.1'));
    }
    expect(
      textOf('Roboto'),
      startsWith('Copyright 2011 Google Inc. All Rights Reserved.'),
    );
    expect(textOf('Roboto'), contains('Apache License'));
    expect(textOf('Roboto'), contains('Version 2.0, January 2004'));
  });

  test('フォントのファイルが同梱されている', () async {
    for (final path in [
      'assets/fonts/ZenMaruGothic-Medium.ttf',
      'assets/fonts/ZenMaruGothic-Bold.ttf',
      'assets/fonts/NotoSansJP-Regular.ttf',
      'assets/fonts/NotoSansJP-Medium.ttf',
      'assets/fonts/NotoSansJP-Bold.ttf',
      'assets/fonts/Roboto-Regular.ttf',
    ]) {
      final data = await rootBundle.load(path);
      expect(data.lengthInBytes, greaterThan(0), reason: path);
    }
  });

  test('pubspec の fonts に、AppFonts の名前で太さごとのファイルがある', () async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json'))
            as List<dynamic>;
    final weights = {
      for (final family in manifest.cast<Map<String, dynamic>>())
        family['family'] as String: [
          for (final font
              in (family['fonts'] as List<dynamic>)
                  .cast<Map<String, dynamic>>())
            font['weight'] as int?,
        ],
    };

    expect(weights[AppFonts.heading], [500, 700]);
    expect(weights[AppFonts.body], [400, 500, 700]);
  });

  test('Web のエンジンが取りに行かないよう、Roboto の名前のフォントを同梱している', () async {
    // Flutter の Web のエンジンは、FontManifest.json に Roboto という名前のフォントがないと、
    // 起動のときに fonts.gstatic.com から読む（#234）。
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json'))
            as List<dynamic>;
    final roboto = manifest.cast<Map<String, dynamic>>().singleWhere(
      (family) => family['family'] == AppFonts.webEngineDefault,
    );

    expect(roboto['fonts'], [
      {'asset': 'assets/fonts/Roboto-Regular.ttf'},
    ]);
  });

  group('サブセットの文字（tool/fonts/subset_fonts.py）', () {
    Future<Set<int>> codePointsOf(String path) async =>
        readCmapCodePoints(await rootBundle.load(path));

    test('ARB の文言の文字が、本文のフォントのすべての太さにある', () async {
      // 文言を足したのにフォントを作り直し忘れると、ここで気づく。
      final arb =
          jsonDecode(File('lib/l10n/app_ja.arb').readAsStringSync())
              as Map<String, dynamic>;
      final used = {
        for (final MapEntry(:key, :value) in arb.entries)
          if (!key.startsWith('@') && value is String) ...value.runes,
      }..removeWhere((rune) => rune < 0x20);

      for (final path in [
        'assets/fonts/NotoSansJP-Regular.ttf',
        'assets/fonts/NotoSansJP-Medium.ttf',
        'assets/fonts/NotoSansJP-Bold.ttf',
      ]) {
        final missing = used.difference(await codePointsOf(path));
        expect(
          missing.map(String.fromCharCode).join(),
          isEmpty,
          reason: '$path にない文字。python3 tool/fonts/subset_fonts.py で作り直す',
        );
      }
    });

    test('かな・第 1 水準・第 2 水準・名前に使う外字（CP932 の拡張）が入っている', () async {
      for (final path in [
        'assets/fonts/NotoSansJP-Regular.ttf',
        'assets/fonts/ZenMaruGothic-Medium.ttf',
      ]) {
        final codePoints = await codePointsOf(path);
        // あ・ア（かな）、亜（第 1 水準の最初）、弌（第 2 水準の最初）、
        // 髙・﨑（IBM 拡張）、①（NEC 特殊文字）
        for (final character in ['あ', 'ア', '亜', '弌', '髙', '﨑', '①']) {
          expect(
            codePoints,
            contains(character.runes.single),
            reason: '$path に $character がない',
          );
        }
      }
    });
  });
}
