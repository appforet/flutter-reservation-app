import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/theme/app_theme.dart';

void main() {
  final scheme = AppTheme.light().colorScheme;

  test('仕様書の「画面の構成」の色の表の色を使う', () {
    expect(scheme.primary, const Color(0xFF2A75AA));
    expect(scheme.onPrimary, const Color(0xFFFFFFFF));
    expect(scheme.primaryContainer, const Color(0xFFD3ECFB));
    expect(scheme.onPrimaryContainer, const Color(0xFF001E30));
    expect(scheme.secondaryContainer, const Color(0xFFCFF0DF));
    expect(scheme.onSecondaryContainer, const Color(0xFF0B2117));
    expect(scheme.tertiaryContainer, const Color(0xFFFFF1C2));
    expect(scheme.onTertiaryContainer, const Color(0xFF2A2000));
    expect(scheme.surface, const Color(0xFFFBFDFF));
    expect(scheme.surfaceContainer, const Color(0xFFEAF4FB));
    expect(scheme.error, const Color(0xFFB3261E));
    expect(AppTheme.todayBadge, const Color(0xFFFFDDE6));
    expect(AppTheme.onTodayBadge, const Color(0xFF5C1130));
  });

  test('基調色は水色（青の系統）である', () {
    expect(
      HSVColor.fromColor(AppTheme.seedColor).hue,
      inInclusiveRange(190, 215),
    );
  });
}
