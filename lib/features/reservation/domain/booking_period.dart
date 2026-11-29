import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:reservation_app/core/time/jst.dart';

/// 当日予約の締切が [cutoffHours] 時間前のとき、[now] の時点で予約できる今日の予約枠の
/// 開始時刻の境目。この時刻より後に始まる予約枠だけを予約できる（ちょうどはできない）。
///
/// 日時選択・確定の直前の確かめ（[BookingPeriod.acceptsStartAt]）と、管理者のホームの
/// 本日の空きの枠数（`openSlotStartsOn`）が、この 1 つの境目を使う（#112 要件 10・18、
/// 技術的な決定 4）。
DateTime sameDayCutoffBoundary(DateTime now, {required int cutoffHours}) =>
    now.add(Duration(hours: cutoffHours));

/// 予約できる期間の日付の範囲（両端を含む）。占有の記録・休業日の購読の鍵に使う
/// （求めた時刻が変わっても、同じ日の範囲なら購読をつなぎ直さない）。
typedef BookingDateRange = ({JstDate first, JstDate last});

/// 予約できる期間（#112 要件 9・10、技術的な決定 4）。
///
/// 予約の決まりの設定の「予約を受け付ける期間」（[daysAhead]）と「当日予約の締切」
/// （[sameDayCutoffHours]）と、求めた時刻 [now] から決まる。
///
/// - 最後の日は、今日の [daysAhead] 日後。
/// - 当日予約を受け付けない（[sameDayCutoffHours] が `null`）なら、翌日から。
/// - 受け付けるなら今日から。ただし今日の予約枠は、開始時刻が「[now]＋締切の時間」
///   より後のものだけ（[acceptsStartAt]）。
///
/// 空き枠の判定・日時選択・確定の直前の確かめ・管理者のホームの本日の空きの数え方は、
/// どれもこの 1 つの判定を使う。
@immutable
class BookingPeriod {
  const BookingPeriod._({
    required this.now,
    required this.daysAhead,
    required this.sameDayCutoffHours,
  });

  /// 現在時刻 [now] と設定から求める。今日は日本時間の日付で決める。
  ///
  /// 設定の値は省略できない（読めないまま既定の値で動かないように。#112 要件 20）。
  factory BookingPeriod.at(
    DateTime now, {
    required int daysAhead,
    required int? sameDayCutoffHours,
  }) => BookingPeriod._(
    now: now,
    daysAhead: daysAhead,
    sameDayCutoffHours: sameDayCutoffHours,
  );

  /// 求めた時刻。今日の予約枠の締切は、この時刻で決める。
  final DateTime now;

  /// 予約を受け付ける期間（今日から何日後の日まで）。
  final int daysAhead;

  /// 当日予約の締切（開始の何時間前まで）。`null` は当日の予約を受け付けない。
  final int? sameDayCutoffHours;

  /// 今日（日本時間）。
  JstDate get today => JstDate.fromInstant(now);

  /// 最初の日。当日予約を受け付けるなら今日、受け付けないなら翌日。
  JstDate get first => sameDayCutoffHours == null ? today.addDays(1) : today;

  /// 最後の日（今日の [daysAhead] 日後）。
  JstDate get last => today.addDays(daysAhead);

  /// 日付の範囲（[first]〜[last]）。
  BookingDateRange get range => (first: first, last: last);

  /// 日時選択の表に出す最初の日。当日予約を受け付けないときも今日にする（今日の
  /// 空き状況を見られるように。今日の予約はお電話で受ける）。予約できるかは、
  /// [first]・[acceptsStartAt] で決める。
  JstDate get shownFirst => today;

  /// 日時選択の表に出す日付の範囲（[shownFirst]〜[last]）。週の区切りと、占有の
  /// 記録・休業日の購読の鍵に使う。
  BookingDateRange get shownRange => (first: shownFirst, last: last);

  /// [date] が、当日予約を受け付けないときの今日（表には出すが、予約はお電話で
  /// 受ける日）か。
  bool isCallOnlyDay(JstDate date) =>
      sameDayCutoffHours == null && date == today;

  bool contains(JstDate date) => !date.isBefore(first) && !date.isAfter(last);

  /// 開始時刻が [startAt] の予約枠を予約できるか。期間の日で、今日なら、開始時刻が
  /// 「[now]＋当日予約の締切の時間」より後のもの（ちょうどの時刻はできない）。
  bool acceptsStartAt(DateTime startAt) {
    final date = JstDate.fromInstant(startAt);
    if (!contains(date)) return false;
    final cutoffHours = sameDayCutoffHours;
    if (date != today || cutoffHours == null) return true;
    return startAt.isAfter(
      sameDayCutoffBoundary(now, cutoffHours: cutoffHours),
    );
  }

  /// 期間の日付を、早い順にすべて並べる。
  List<JstDate> get dates => [
    for (var day = first; !day.isAfter(last); day = day.addDays(1)) day,
  ];

  @override
  bool operator ==(Object other) =>
      other is BookingPeriod &&
      other.now == now &&
      other.daysAhead == daysAhead &&
      other.sameDayCutoffHours == sameDayCutoffHours;

  @override
  int get hashCode => Object.hash(now, daysAhead, sameDayCutoffHours);

  @override
  String toString() => 'BookingPeriod($first〜$last, 締切: $sameDayCutoffHours)';
}
