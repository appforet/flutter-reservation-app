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

  /// ホームの「11月25日（水）はお休みです」の行の背景（デザイン案のホーム）。
  static const Color closedDayNotice = Color(0xFFFFDDE6);

  /// [closedDayNotice] の上の文字の色。
  static const Color onClosedDayNotice = Color(0xFF3E0016);

  /// メニューの料金の文字。
  static const Color price = Color(0xFF1F5E8A);

  /// 日時選択の表の、土曜の列の見出しの文字（#33 要件 31）。
  static const Color saturdayText = Color(0xFF1F5FB8);

  /// 日時選択の表の、日曜の列の見出しの文字（#33 要件 31）。
  static const Color sundayText = Color(0xFFC62828);

  /// 日時選択の表の、見出しの行と時刻の列の背景。
  static const Color slotTableHeader = Color(0xFFF4F9FD);

  /// 日時選択の表の外枠。
  static const Color slotTableBorder = Color(0xFFDCE6EE);

  /// 日時選択の表の、ます目の区切りの線。
  static const Color slotTableGrid = Color(0xFFEEF2F5);

  /// 「×」（予約できない）の印の文字（薄い灰色、#33 要件 35）。
  static const Color slotUnavailableText = Color(0xFF6B7278);

  /// 「-」（受け付けていない）のますの地（灰色、#33 要件 35）。
  static const Color slotNotAcceptingBackground = Color(0xFFE6ECF0);

  /// 「-」（受け付けていない）の印の文字。
  static const Color slotNotAcceptingText = Color(0xFF5A6168);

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
      // カード（下部タブは AppGlassTabBarColors の色を使う）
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
