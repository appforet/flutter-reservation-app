import 'dart:typed_data';

/// TrueType のフォントの `cmap` の表を読み、フォントにある文字（Unicode のコードポイント）を返す。
///
/// テストで、同梱のフォントに文字があるかを確かめるためのもの。Unicode の表の
/// 形式 4（BMP）と形式 12（全体）だけを読む。
Set<int> readCmapCodePoints(ByteData font) {
  final numTables = font.getUint16(4);
  int? cmapOffset;
  for (var i = 0; i < numTables; i++) {
    final record = 12 + i * 16;
    final tag = String.fromCharCodes([
      for (var j = 0; j < 4; j++) font.getUint8(record + j),
    ]);
    if (tag == 'cmap') cmapOffset = font.getUint32(record + 8);
  }
  if (cmapOffset == null) throw const FormatException('cmap の表がありません');

  final codePoints = <int>{};
  final subtables = font.getUint16(cmapOffset + 2);
  for (var i = 0; i < subtables; i++) {
    final record = cmapOffset + 4 + i * 8;
    final platform = font.getUint16(record);
    final encoding = font.getUint16(record + 2);
    // Unicode（platform 0）と Windows の Unicode（platform 3、encoding 1・10）だけ。
    final isUnicode =
        platform == 0 || (platform == 3 && (encoding == 1 || encoding == 10));
    if (!isUnicode) continue;
    final offset = cmapOffset + font.getUint32(record + 4);
    switch (font.getUint16(offset)) {
      case 4:
        _readFormat4(font, offset, codePoints);
      case 12:
        _readFormat12(font, offset, codePoints);
    }
  }
  return codePoints;
}

void _readFormat4(ByteData font, int offset, Set<int> out) {
  final segCount = font.getUint16(offset + 6) ~/ 2;
  final endCodes = offset + 14;
  final startCodes = endCodes + segCount * 2 + 2;
  final idDeltas = startCodes + segCount * 2;
  final idRangeOffsets = idDeltas + segCount * 2;
  for (var s = 0; s < segCount; s++) {
    final end = font.getUint16(endCodes + s * 2);
    final start = font.getUint16(startCodes + s * 2);
    final delta = font.getUint16(idDeltas + s * 2);
    final rangeOffset = font.getUint16(idRangeOffsets + s * 2);
    for (var code = start; code <= end && code != 0xFFFF; code++) {
      int glyph;
      if (rangeOffset == 0) {
        glyph = (code + delta) & 0xFFFF;
      } else {
        final address =
            idRangeOffsets + s * 2 + rangeOffset + (code - start) * 2;
        glyph = font.getUint16(address);
        if (glyph != 0) glyph = (glyph + delta) & 0xFFFF;
      }
      if (glyph != 0) out.add(code);
    }
  }
}

void _readFormat12(ByteData font, int offset, Set<int> out) {
  final groups = font.getUint32(offset + 12);
  for (var g = 0; g < groups; g++) {
    final group = offset + 16 + g * 12;
    final start = font.getUint32(group);
    final end = font.getUint32(group + 4);
    for (var code = start; code <= end; code++) {
      out.add(code);
    }
  }
}
