import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/booking_period.dart';
import 'package:reservation_app/features/reservation/domain/slot_minutes.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

/// 日時選択の表のます目の印（#33 要件 35）。
enum SlotMark {
  /// ○: その時刻から選んだメニューを予約できる（空き枠）。
  available,

  /// ×: 営業時間内で予約できる期間内だが、予約が入っている、所要時間ぶんが
  /// 空いていない、または営業時間の終わりまでに収まらない。
  unavailable,

  /// -: 定休日・休業日・営業時間外・予約できる期間の外・当日予約の締切を過ぎた
  /// 今日の予約枠・過ぎた時刻。
  notAccepting,

  /// 電話の印: 当日予約を受け付けないときの今日の予約枠で、[available] と同じく
  /// 空いているもの。アプリでは予約できず、押すとお電話での予約を案内する。
  callToBook,
}

/// 空き枠の判定（要件 14〜18、技術的な決定 55）。
///
/// 担当者 1 人分の占有の記録を入力に取る。空き枠の一覧（[allAvailableSlots]）も、
/// 日時選択の表のます目（[markAt]）も、この 1 か所の判定を使う
/// （#33 技術的な決定 4）。Flutter にも Firebase にも依存しない。
class SlotAvailability {
  SlotAvailability({
    required this.period,
    required this.hours,
    required this.closedDates,
    required Iterable<DateTime> occupiedSlotStarts,
    required this.durationMinutes,
    required this.slotIntervalMinutes,
  }) : _occupiedByDate = _groupByDate(occupiedSlotStarts);

  /// 予約できる期間。
  final BookingPeriod period;

  /// 曜日ごとの営業時間。
  final BusinessHours hours;

  /// 休業日（`dateOverrides`）。
  final Set<JstDate> closedDates;

  /// 選んだメニューの所要時間（分）。
  final int durationMinutes;

  /// 予約枠の間隔（分。30 か 60、#112 要件 8）。予約枠の並びだけに使い、占有の
  /// 記録との重なりは、これまでどおり 30 分（`slotMinutes`）ごとに見る
  /// （#112 技術的な決定 3）。
  final int slotIntervalMinutes;

  /// 占有の記録の開始時刻（日本時間の 0:00 からの分）を、日付ごとに分けたもの。
  final Map<JstDate, List<int>> _occupiedByDate;

  /// [date] の営業時間。定休日・休業日・期間の外の日は `null`。
  DayHours? acceptingHoursOf(JstDate date) {
    if (!period.contains(date) || closedDates.contains(date)) return null;
    return hours.of(date);
  }

  /// [date] の、日時選択の表に出す営業時間。予約できる期間の日（[acceptingHoursOf]）
  /// に加えて、当日予約を受け付けないときの今日（[BookingPeriod.isCallOnlyDay]）も
  /// 返す。定休日・休業日は `null`。
  DayHours? shownHoursOf(JstDate date) {
    if (!period.isCallOnlyDay(date)) return acceptingHoursOf(date);
    if (closedDates.contains(date)) return null;
    return hours.of(date);
  }

  /// [date] がお休み（定休日・休業日）か。日時選択の表で、その日の列を「休」にする。
  ///
  /// 予約できる期間の外の日（今日など）も、曜日の営業時間と休業日で決める。
  /// 営業する日の営業時間外や、期間の外の営業日は、お休みではない（「-」）。
  bool isClosedOn(JstDate date) =>
      closedDates.contains(date) || hours.of(date) == null;

  /// [date] の [time] から予約できるかの印。
  ///
  /// 当日予約を受け付けないときの今日は、開始時刻が今より後で空いている予約枠を
  /// [SlotMark.callToBook] にする（予約済みは ×、過ぎた時刻は −）。
  SlotMark markAt(JstDate date, JstTime time) {
    final callOnly = period.isCallOnlyDay(date);
    final dayHours = shownHoursOf(date);
    if (dayHours == null) return SlotMark.notAccepting;
    final open = dayHours.openTime.minutesSinceMidnight;
    final close = dayHours.closeTime.minutesSinceMidnight;
    final start = time.minutesSinceMidnight;
    // 予約枠は営業時間の開始時刻から、予約枠の間隔おきに並ぶ（要件 16、
    // #112 要件 8）。
    if (start < open ||
        start >= close ||
        (start - open) % slotIntervalMinutes != 0) {
      return SlotMark.notAccepting;
    }
    // 間隔を変える前に入った、予約枠に当たらない時刻の予約も、占有の記録で
    // 時間を押さえたまま（#112 要件 14）。
    // 今日の予約枠は、当日予約の締切より後のものだけ（#112 要件 10・15）。
    final startAt = date.at(time);
    if (callOnly
        ? !startAt.isAfter(period.now)
        : !period.acceptsStartAt(startAt)) {
      return SlotMark.notAccepting;
    }
    final end = start + durationMinutes;
    if (end > close) return SlotMark.unavailable;
    final overlaps = (_occupiedByDate[date] ?? const <int>[]).any(
      (occupied) => occupied < end && start < occupied + slotMinutes,
    );
    if (overlaps) return SlotMark.unavailable;
    return callOnly ? SlotMark.callToBook : SlotMark.available;
  }

  /// 今日の予約枠の印が、時間がたって「−」に変わるいちばん早い時刻。日時選択は、
  /// この時刻に予約できる期間を求め直させる（#112 要件 15）。
  ///
  /// 当日予約を受け付けるときは、今予約できるいちばん早い予約枠の締切（開始時刻の
  /// 締切の時間前）。受け付けないときは、今より後に始まるいちばん早い予約枠の開始
  /// 時刻（電話の印を、過ぎた時刻に残さない）。今日に変わる予約枠がなければ `null`。
  DateTime? nextTodayChangeAt() {
    final today = period.today;
    final dayHours = shownHoursOf(today);
    if (dayHours == null) return null;
    final starts = slotStartsBetween(
      dayHours.openTime,
      dayHours.closeTime,
      intervalMinutes: slotIntervalMinutes,
    ).map(today.at);
    final cutoffHours = period.sameDayCutoffHours;
    if (cutoffHours == null) {
      return starts.where((start) => start.isAfter(period.now)).firstOrNull;
    }
    return starts
        .where(period.acceptsStartAt)
        .firstOrNull
        ?.subtract(Duration(hours: cutoffHours));
  }

  /// [date] の予約枠の開始時刻（営業時間の開始時刻から、予約枠の間隔おき）。
  List<JstTime> slotTimesOf(JstDate date) {
    final dayHours = acceptingHoursOf(date);
    if (dayHours == null) return const [];
    return slotStartsBetween(
      dayHours.openTime,
      dayHours.closeTime,
      intervalMinutes: slotIntervalMinutes,
    );
  }

  /// [dates] の中に空き枠が 1 つでもあるか。
  bool hasAvailableIn(Iterable<JstDate> dates) => dates.any(
    (date) => slotTimesOf(
      date,
    ).any((time) => markAt(date, time) == SlotMark.available),
  );

  /// 予約できる期間のどこかに空き枠が 1 つでもあるか。
  ///
  /// 期間の全部の枠を調べるので、一度だけ計算して覚えておく。
  late final bool hasAnyAvailable = hasAvailableIn(period.dates);

  /// 予約できる期間の全部の空き枠の開始時刻を、早い順に返す。
  List<DateTime> allAvailableSlots() => [
    for (final date in period.dates)
      for (final time in slotTimesOf(date))
        if (markAt(date, time) == SlotMark.available) date.at(time),
  ];

  static Map<JstDate, List<int>> _groupByDate(Iterable<DateTime> starts) {
    final result = <JstDate, List<int>>{};
    for (final start in starts) {
      result
          .putIfAbsent(JstDate.fromInstant(start), () => [])
          .add(JstTime.fromInstant(start).minutesSinceMidnight);
    }
    return result;
  }
}

/// [open] から [close] の前までの、[intervalMinutes]（予約枠の間隔）おきの時刻
/// （予約枠の開始時刻の並び、#112 要件 8）。
///
/// 予約枠の並び（[SlotAvailability.slotTimesOf]）、日時選択の表の行
/// （`WeekGrid`）、空きの予約枠（`openSlotStartsOn`）は、どれもこの関数で作る。
List<JstTime> slotStartsBetween(
  JstTime open,
  JstTime close, {
  required int intervalMinutes,
}) => [
  for (
    var minutes = open.minutesSinceMidnight;
    minutes < close.minutesSinceMidnight;
    minutes += intervalMinutes
  )
    JstTime.fromMinutes(minutes),
];

/// 空き枠の計算（テスト方針 1）。入力は営業時間、休業日、担当者 1 人分の占有の
/// 記録、メニューの所要時間、現在時刻と予約の決まり（予約を受け付ける期間・
/// 当日予約の締切・予約枠の間隔）で、出力は空き枠の開始時刻の一覧である。
List<DateTime> availableSlots({
  required BusinessHours hours,
  required Set<JstDate> closedDates,
  required Iterable<DateTime> occupiedSlotStarts,
  required int durationMinutes,
  required DateTime now,
  required int daysAhead,
  required int? sameDayCutoffHours,
  required int slotIntervalMinutes,
}) => SlotAvailability(
  period: BookingPeriod.at(
    now,
    daysAhead: daysAhead,
    sameDayCutoffHours: sameDayCutoffHours,
  ),
  hours: hours,
  closedDates: closedDates,
  occupiedSlotStarts: occupiedSlotStarts,
  durationMinutes: durationMinutes,
  slotIntervalMinutes: slotIntervalMinutes,
).allAvailableSlots();
