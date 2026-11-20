import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:reservation_app/core/time/jst.dart';

/// 日本時間の 1 日に始まる予約の、開始時刻の範囲（スタッフの予約一覧、要件 44）。
///
/// [start] 以上、[end] 未満。Firestore のクエリ（`startAt` の
/// `isGreaterThanOrEqualTo` と `isLessThan`）と、テストの偽物のリポジトリの
/// 絞り込み（[contains]）の両方がこの範囲を使う。
@immutable
class ReservationDayRange {
  const ReservationDayRange._({required this.start, required this.end});

  /// 日本時間の [date] の 0:00 から、翌日の 0:00 より前まで。
  factory ReservationDayRange.of(JstDate date) => ReservationDayRange._(
    start: date.at(const JstTime(0, 0)),
    end: date.addDays(1).at(const JstTime(0, 0)),
  );

  /// 範囲の始まり（含む）。UTC。
  final DateTime start;

  /// 範囲の終わり（含まない）。UTC。
  final DateTime end;

  /// 開始時刻が [startAt] の予約が、この範囲に入るか。
  bool contains(DateTime startAt) =>
      !startAt.isBefore(start) && startAt.isBefore(end);
}
