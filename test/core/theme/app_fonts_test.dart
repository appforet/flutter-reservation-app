import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('同梱のフォントの SIL OFL のライセンスが、アプリのライセンスの一覧に出る', () async {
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
  });

  test('フォントのファイルが同梱されている', () async {
    for (final path in [
      'assets/fonts/ZenMaruGothic-Medium.ttf',
      'assets/fonts/ZenMaruGothic-Bold.ttf',
      'assets/fonts/NotoSansJP-Regular.ttf',
      'assets/fonts/NotoSansJP-Medium.ttf',
      'assets/fonts/NotoSansJP-Bold.ttf',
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
}
