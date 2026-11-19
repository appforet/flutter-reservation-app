import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/time/jst.dart';

part 'business_hours.freezed.dart';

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
}
