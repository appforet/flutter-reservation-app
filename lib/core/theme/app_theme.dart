import 'package:flutter/material.dart';

/// Material 3 の標準の部品を使い、色は 1 色の基調色から自動生成する。
abstract final class AppTheme {
  static const Color seedColor = Colors.teal;

  static ThemeData light() => ThemeData(colorSchemeSeed: seedColor);
}
