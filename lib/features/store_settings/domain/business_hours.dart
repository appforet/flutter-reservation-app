import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/slot_minutes.dart';

part 'business_hours.freezed.dart';

/// 営業時間の時刻の選択肢。0:00〜23:30 の 30 分ごと（要件 49）。
final List<JstTime> businessHoursTimeOptions = List.unmodifiable([
  for (var minutes = 0; minutes < 24 * 60; minutes += slotMinutes)
    JstTime.fromMinutes(minutes),
]);

/// 30 分の区切りの時刻か。
bool _isOnStep(JstTime time) => time.minutesSinceMidnight % slotMinutes == 0;

/// 1 つの曜日の営業時間。定休日（[isOpen] が `false`）でも時刻は持つ。
@freezed
abstract class DayHours with _$DayHours {
  const factory DayHours({
    /// 営業するか（`false` なら定休日）。
    required bool isOpen,

    /// 開始時刻。
    required JstTime openTime,

    /// 終了時刻。
    required JstTime closeTime,
  }) = _DayHours;
  const DayHours._();

  /// 定休日にした曜日・まだ決まっていない曜日の、画面で最初に出す時刻（初期データと同じ）。
  static const defaultClosed = DayHours(
    isOpen: false,
    openTime: JstTime(10, 0),
    closeTime: JstTime(19, 0),
  );

  /// [other] と、画面と保存で同じ営業時間か。定休日どうしは、時刻に関係なく同じとみなす
  /// （定休日の時刻は画面に出ず、読むときも既定の時刻として扱うため。PR #285 のレビュー）。
  bool sameAs(DayHours other) => (!isOpen && !other.isOpen) || this == other;

  /// 保存できるか（要件 49）。営業する日は、時刻が 30 分単位で、終了が開始より後。
  /// 定休日は時刻を使わないので、いつでも保存できる（ルールも定休日の時刻は形だけを確かめる）。
  bool get canSave =>
      !isOpen ||
      (_isOnStep(openTime) &&
          _isOnStep(closeTime) &&
          closeTime.compareTo(openTime) > 0);
}

/// 曜日ごとの営業時間（`stores/{storeId}/settings/businessHours`）。
@freezed
abstract class BusinessHours with _$BusinessHours {
  const factory BusinessHours({
    /// 曜日（`DateTime.monday`〜`DateTime.sunday`）ごとの営業時間。
    /// 値のない曜日は定休日として扱う。
    required Map<int, DayHours> byWeekday,
  }) = _BusinessHours;
  const BusinessHours._();

  /// 画面で編集できる形にする。決まっていない曜日を、定休日（[DayHours.defaultClosed]）で埋める。
  factory BusinessHours.editable(BusinessHours hours) => BusinessHours(
    byWeekday: {
      for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++)
        weekday: hours.byWeekday[weekday] ?? DayHours.defaultClosed,
    },
  );

  /// 営業時間が決まっていない店舗（すべての曜日が定休日）。
  static const allClosed = BusinessHours(byWeekday: {});

  /// [date] の曜日の営業時間。決まっていない曜日は `null`（定休日）。
  DayHours? of(JstDate date) => onWeekday(date.weekday);

  /// 曜日 [weekday]（`DateTime.monday`〜`DateTime.sunday`）の営業時間。
  /// 営業しない曜日と、決まっていない曜日は `null`（定休日）。
  DayHours? onWeekday(int weekday) {
    final hours = byWeekday[weekday];
    return hours != null && hours.isOpen ? hours : null;
  }

  /// [weekday] の営業時間を [hours] に替えたもの。
  BusinessHours withDay(int weekday, DayHours hours) =>
      BusinessHours(byWeekday: {...byWeekday, weekday: hours});

  /// 保存できるか。月〜日のすべてが決まっていて、どの曜日も [DayHours.canSave]。
  bool get canSave => [
    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++)
      byWeekday[weekday],
  ].every((hours) => hours != null && hours.canSave);
}
