import 'package:freezed_annotation/freezed_annotation.dart';

part 'booking_rules.freezed.dart';

/// 予約の決まりの設定（`stores/{storeId}/settings/bookingRules`、#112 技術的な決定 1）。
///
/// スタッフが営業時間・予約枠の画面の「予約枠の設定」で選ぶ。値はどれも、下の
/// 選択肢のどれか。ドキュメントやフィールドがないときは、既定の値（[defaults]。
/// 今までの決まりと同じ）として読む。アプリは 4 つを毎回まとめて書く。
@freezed
abstract class BookingRules with _$BookingRules {
  const factory BookingRules({
    /// 予約枠の間隔（分）。[slotIntervalMinutesOptions] のどれか。
    @Default(30) int slotIntervalMinutes,

    /// 予約を受け付ける期間（今日から何日後の日まで）。[bookingDaysAheadOptions] のどれか。
    @Default(30) int bookingDaysAhead,

    /// 当日予約の締切（開始の何時間前まで）。`null` は当日の予約を受け付けない。
    /// [sameDayCutoffHoursOptions] のどれか。
    int? sameDayCutoffHours,

    /// キャンセル受付期限（予約日の前日の何時まで。日本時間）。24 は予約日の 0:00。
    /// [customerCancelDeadlineHourOptions] のどれか。
    @Default(24) int customerCancelDeadlineHour,
  }) = _BookingRules;

  /// 設定がないときの値（今までの決まりと同じ）。
  static const defaults = BookingRules();

  /// 予約枠の間隔の選択肢。
  static const slotIntervalMinutesOptions = [30, 60];

  /// 予約を受け付ける期間の選択肢。
  static const bookingDaysAheadOptions = [14, 30, 60, 90];

  /// 当日予約の締切の選択肢（`null` は受け付けない）。
  static const sameDayCutoffHoursOptions = <int?>[null, 1, 2, 3, 6];

  /// キャンセル受付期限の選択肢（前日12時〜前日24時）。
  static const customerCancelDeadlineHourOptions = [12, 15, 18, 21, 24];
}
