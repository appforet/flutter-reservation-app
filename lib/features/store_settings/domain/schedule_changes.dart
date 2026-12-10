import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

part 'schedule_changes.freezed.dart';

/// 予約の決まりの項目（「変えた項目」の単位。#281 要件 9）。
enum BookingRuleField {
  slotIntervalMinutes,
  bookingDaysAhead,
  sameDayCutoffHours,
  customerCancelDeadlineHour;

  /// [a] と [b] で、この項目の値が同じか。
  bool same(BookingRules a, BookingRules b) => switch (this) {
    slotIntervalMinutes => a.slotIntervalMinutes == b.slotIntervalMinutes,
    bookingDaysAhead => a.bookingDaysAhead == b.bookingDaysAhead,
    sameDayCutoffHours => a.sameDayCutoffHours == b.sameDayCutoffHours,
    customerCancelDeadlineHour =>
      a.customerCancelDeadlineHour == b.customerCancelDeadlineHour,
  };

  /// [target] の、この項目だけを [from] の値にしたもの。
  BookingRules copy(BookingRules target, {required BookingRules from}) =>
      switch (this) {
        slotIntervalMinutes => target.copyWith(
          slotIntervalMinutes: from.slotIntervalMinutes,
        ),
        bookingDaysAhead => target.copyWith(
          bookingDaysAhead: from.bookingDaysAhead,
        ),
        sameDayCutoffHours => target.copyWith(
          sameDayCutoffHours: from.sameDayCutoffHours,
        ),
        customerCancelDeadlineHour => target.copyWith(
          customerCancelDeadlineHour: from.customerCancelDeadlineHour,
        ),
      };
}

/// 営業時間・予約枠の画面で、スタッフが変えた項目（#281 要件 9、技術的な決定 4）。
///
/// 単位は、営業時間は曜日ごと、予約の決まりは 4 つの項目ごと、休業日は日付ごと
/// （足す日・外す日）。書くときは、書く時点の最新の値に、この項目だけを差し替える
/// （[planScheduleWrite]）。
@freezed
abstract class ScheduleChanges with _$ScheduleChanges {
  const factory ScheduleChanges({
    /// 変えた曜日（`DateTime.monday`〜`DateTime.sunday`）の営業時間。
    @Default(<int, DayHours>{}) Map<int, DayHours> days,

    /// 変えた予約の決まりの項目。値は [ruleValues] の、その項目。
    @Default(<BookingRuleField>{}) Set<BookingRuleField> ruleFields,

    /// 変えた予約の決まりの値（[ruleFields] の項目だけを使う）。
    @Default(BookingRules.defaults) BookingRules ruleValues,

    /// 足す休業日。
    @Default(<JstDate>{}) Set<JstDate> addedClosedDates,

    /// 外す休業日。
    @Default(<JstDate>{}) Set<JstDate> removedClosedDates,
  }) = _ScheduleChanges;
  const ScheduleChanges._();

  /// 変えた項目がないか。
  bool get isEmpty =>
      days.isEmpty &&
      ruleFields.isEmpty &&
      addedClosedDates.isEmpty &&
      removedClosedDates.isEmpty;

  /// 曜日 [weekday] の営業時間を [hours] に変えたもの。
  ScheduleChanges withDay(int weekday, DayHours hours) =>
      copyWith(days: {...days, weekday: hours});

  /// 予約の決まりの項目 [field] を、[rules] のその項目の値に変えたもの。
  ScheduleChanges withRule(BookingRuleField field, BookingRules rules) =>
      copyWith(
        ruleFields: {...ruleFields, field},
        ruleValues: field.copy(ruleValues, from: rules),
      );

  /// [today] より前の足す日・外す日を除いたもの（過去の日は書かない。#281 要件 7）。
  ScheduleChanges withoutClosedDatesBefore(JstDate today) {
    bool notPast(JstDate date) => !date.isBefore(today);
    return copyWith(
      addedClosedDates: addedClosedDates.where(notPast).toSet(),
      removedClosedDates: removedClosedDates.where(notPast).toSet(),
    );
  }

  /// [base] の営業時間に、変えた曜日を当てたもの（決まっていない曜日は定休日で埋める）。
  BusinessHours applyToBusinessHours(BusinessHours base) => BusinessHours(
    byWeekday: {...BusinessHours.editable(base).byWeekday, ...days},
  );

  /// [base] の予約の決まりに、変えた項目を当てたもの。
  BookingRules applyToBookingRules(BookingRules base) => ruleFields.fold(
    base,
    (rules, field) => field.copy(rules, from: ruleValues),
  );
}

/// 1 回の保存で書く値（[planScheduleWrite]）。`null` のドキュメントには書かない。
typedef ScheduleWrite = ({
  BusinessHours? businessHours,
  BookingRules? bookingRules,
  Set<JstDate> addClosedDates,
  Set<JstDate> removeClosedDates,
});

/// 書く時点の最新の値に、変えた項目 [changes] だけを差し替えて、書く値を作る
/// （#281 要件 12）。営業時間は月〜日をまとめて、予約の決まりは 4 つの項目をまとめて
/// 書く（セキュリティルールがすべてを求めるため）。変えた項目がない設定は書かない。
///
/// [latestBusinessHours]・[latestBookingRules] は、画面に出すときと同じ読み方で読んだ
/// もの（ドキュメントがない・選択肢の外の値は、既定の値に直したもの）を渡す。読んだ
/// ままの値を書き戻すと、変えていない項目の外れた値でルールに拒まれ、認証の失効として
/// ログアウトになるため。
///
/// 書く営業時間が [BusinessHours.canSave] を満たさない（変えていない曜日に、30 分単位で
/// ない時刻などが残っている）ときは、[UnsavableBusinessHoursException] を投げる。
/// 休業日は、[today] より前の日を書かない（ルールが過去の日の追加を拒むため。要件 7）。
ScheduleWrite planScheduleWrite(
  ScheduleChanges changes, {
  required BusinessHours latestBusinessHours,
  required BookingRules latestBookingRules,
  required JstDate today,
}) {
  final hours = changes.days.isEmpty
      ? null
      : changes.applyToBusinessHours(latestBusinessHours);
  if (hours != null && !hours.canSave) {
    throw const UnsavableBusinessHoursException();
  }
  final closed = changes.withoutClosedDatesBefore(today);
  return (
    businessHours: hours,
    bookingRules: changes.ruleFields.isEmpty
        ? null
        : changes.applyToBookingRules(latestBookingRules),
    addClosedDates: closed.addedClosedDates,
    removeClosedDates: closed.removedClosedDates,
  );
}

/// 書く営業時間が保存できない形（[BusinessHours.canSave] が `false`）なので、書かなかった
/// こと（[planScheduleWrite]）。保存の失敗（通信の失敗と同じ知らせ）として扱う。
final class UnsavableBusinessHoursException implements Exception {
  const UnsavableBusinessHoursException();

  @override
  String toString() => 'UnsavableBusinessHoursException';
}
