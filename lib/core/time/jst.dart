import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// 日本時間（Asia/Tokyo）。表示も判定も、すべてこのタイムゾーンで行う（要件 19）。
///
/// 端末のタイムゾーンには依存しない。初めて使うときに `timezone` パッケージの
/// データを読み込む（トップレベルの変数は、初めて読まれたときに初期化される）。
/// 日本には夏時間がないので、読み込むのは前後 10 年分の小さいデータでよい。
final tz.Location _tokyo = () {
  tz_data.initializeTimeZones();
  return tz.getLocation('Asia/Tokyo');
}();

/// 日本時間の「日付だけ」（技術的な決定 29）。`DateTime` をそのまま持ち回らない。
///
/// Flutter にも Firebase にも依存しないので、各機能の `domain` から使える。
@immutable
class JstDate implements Comparable<JstDate> {
  const JstDate(this.year, this.month, this.day);

  /// [instant] の時刻の、日本時間での日付。
  factory JstDate.fromInstant(DateTime instant) {
    final local = tz.TZDateTime.from(instant, _tokyo);
    return JstDate(local.year, local.month, local.day);
  }

  /// `yyyy-MM-dd` の形の文字列（休業日のドキュメントの ID など）から作る。
  factory JstDate.parse(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) throw FormatException('日付の形ではありません', value);
    final date = JstDate(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
    );
    // 2026-02-30 のような、存在しない日付を弾く。
    if (date.addDays(0) != date) {
      throw FormatException('存在しない日付です', value);
    }
    return date;
  }

  final int year;
  final int month;
  final int day;

  /// 曜日。`DateTime.monday`（1）〜`DateTime.sunday`（7）。
  int get weekday => _utcMidnight.weekday;

  JstDate addDays(int days) {
    final moved = DateTime.utc(year, month, day + days);
    return JstDate(moved.year, moved.month, moved.day);
  }

  /// この日から [other] までの日数（[other] が前の日なら負の数）。
  int daysUntil(JstDate other) =>
      other._utcMidnight.difference(_utcMidnight).inDays;

  /// 日本時間のこの日の [time] の時刻（UTC の `DateTime`）。
  ///
  /// `tz.TZDateTime` のまま返すと、普通の `DateTime` との `==` が比べる向きで
  /// 変わるので、普通の UTC の `DateTime` にして返す。
  DateTime at(JstTime time) => DateTime.fromMillisecondsSinceEpoch(
    tz.TZDateTime(
      _tokyo,
      year,
      month,
      day,
      time.hour,
      time.minute,
    ).millisecondsSinceEpoch,
    isUtc: true,
  );

  /// `yyyy-MM-dd` の形の文字列。
  String toIsoString() => '${_pad(year, 4)}-${_pad(month, 2)}-${_pad(day, 2)}';

  /// 日付の比較と日数の計算に使う、UTC のその日の 0:00（夏時間の影響を受けない）。
  DateTime get _utcMidnight => DateTime.utc(year, month, day);

  bool isBefore(JstDate other) => compareTo(other) < 0;

  bool isAfter(JstDate other) => compareTo(other) > 0;

  @override
  int compareTo(JstDate other) => _utcMidnight.compareTo(other._utcMidnight);

  @override
  bool operator ==(Object other) =>
      other is JstDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => 'JstDate(${toIsoString()})';
}

/// 日本時間の「時刻だけ」（技術的な決定 29）。0:00〜23:59 の分の単位。
@immutable
class JstTime implements Comparable<JstTime> {
  const JstTime(this.hour, this.minute)
    : assert(hour >= 0 && hour < 24, 'hour は 0〜23'),
      assert(minute >= 0 && minute < 60, 'minute は 0〜59');

  /// 0:00 からの分から作る。
  factory JstTime.fromMinutes(int minutes) =>
      JstTime(minutes ~/ 60, minutes % 60);

  /// [instant] の時刻の、日本時間での時刻。
  factory JstTime.fromInstant(DateTime instant) {
    final local = tz.TZDateTime.from(instant, _tokyo);
    return JstTime(local.hour, local.minute);
  }

  /// `"10:00"` の形の文字列（営業時間の `openTime`・`closeTime`）から作る。
  factory JstTime.parse(String value) {
    final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(value);
    final hour = match == null ? null : int.parse(match[1]!);
    final minute = match == null ? null : int.parse(match[2]!);
    if (hour == null || minute == null || hour > 23 || minute > 59) {
      throw FormatException('時刻の形ではありません', value);
    }
    return JstTime(hour, minute);
  }

  final int hour;
  final int minute;

  int get minutesSinceMidnight => hour * 60 + minute;

  /// [minutes] 分あとの時刻。0:00 からの分で 24 時間を超える場合は使えない。
  JstTime addMinutes(int minutes) =>
      JstTime.fromMinutes(minutesSinceMidnight + minutes);

  /// `"10:00"` の形の文字列。
  String toHhMm() => '${_pad(hour, 2)}:${_pad(minute, 2)}';

  @override
  int compareTo(JstTime other) =>
      minutesSinceMidnight.compareTo(other.minutesSinceMidnight);

  @override
  bool operator ==(Object other) =>
      other is JstTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() => 'JstTime(${toHhMm()})';
}

String _pad(int value, int width) => value.toString().padLeft(width, '0');
