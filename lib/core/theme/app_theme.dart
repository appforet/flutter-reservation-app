import 'package:flutter/material.dart';

/// アプリの見た目。色の値はここ 1 か所にまとめる（技術的な決定 30）。
///
/// Material 3 の標準の部品を使い、色は水色の基調色から `ColorScheme.fromSeed` で作って、
/// 仕様書の「画面の構成」の色の表で決めた色だけを上書きする。
abstract final class AppTheme {
  /// 基調色（水色）。
  static const Color seedColor = Color(0xFF5BB4E5);

  /// ピンクの差し色。スタッフの予約一覧の「今日」の印だけに使う。
  static const Color todayBadge = Color(0xFFFFDDE6);

  /// [todayBadge] の上の文字の色。
  static const Color onTodayBadge = Color(0xFF5C1130);

  static ThemeData light() => ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: seedColor).copyWith(
      // 主なボタン、選んだ日付、選択中のスイッチ
      primary: const Color(0xFF2A75AA),
      onPrimary: const Color(0xFFFFFFFF),
      // ログイン画面のアイコンの背景、「メニューを追加」のボタン
      primaryContainer: const Color(0xFFD3ECFB),
      onPrimaryContainer: const Color(0xFF001E30),
      // ミント: 「お客さんとして試す」、「予約済み」の印など
      secondaryContainer: const Color(0xFFCFF0DF),
      onSecondaryContainer: const Color(0xFF0B2117),
      // イエロー: デモ用スタッフの案内の帯
      tertiaryContainer: const Color(0xFFFFF1C2),
      onTertiaryContainer: const Color(0xFF2A2000),
      // 画面の背景
      surface: const Color(0xFFFBFDFF),
      // カード、下部タブの背景
      surfaceContainer: const Color(0xFFEAF4FB),
      // 入力欄のエラー、キャンセルのボタンの文字、失敗の通知
      error: const Color(0xFFB3261E),
    ),
    // 入力欄は枠線の形にする（構成案のログイン・新規登録）。
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );
}
