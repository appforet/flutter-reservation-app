import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/async/combine_async.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/home/domain/upcoming_closed_days.dart';
import 'package:reservation_app/features/reservation/application/day_slot_sources_provider.dart';
import 'package:reservation_app/features/reservation/data/availability_repository.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_providers.g.dart';

/// ホームに出す休業日の範囲（今日〜今日の 30 日後）。今日は時計から得る
/// （#33 技術的な決定 6）。ホームが開いている間は同じ値を使い、開いたまま
/// 日本時間の日付が変わったときは、ホームの画面がこれを読み直させる。
@riverpod
UpcomingClosedDays homeClosedDaysRange(Ref ref) =>
    UpcomingClosedDays.at(ref.watch(clockProvider).now());

/// お店の画面の営業時間・臨時休業の部分に出すもの。
typedef HomeHours = ({BusinessHours hours, List<JstDate> closedDays});

/// お店の画面の営業時間・臨時休業の部分（曜日ごとの営業時間と、今日〜今日の 30 日後の
/// 休業日を早い順に並べたもの）。ホームのお店の情報は、毎週の営業時間だけを使うので、
/// これを使わない（休業日の読み込みを待たない）。
///
/// 2 つを 1 つの部分として、まとめて読み込み中・失敗にする（#33 要件 15）。
/// どちらかが更新されると、表示も変わる（#33 要件 13）。
///
/// 休業日は範囲ごとに別の購読になるので、開いたまま 0 時をまたいで範囲が変わった
/// ときは、新しい範囲の休業日が届くまで、いったん読み込み中になる。
@riverpod
AsyncValue<HomeHours> homeHours(Ref ref) {
  final range = ref.watch(homeClosedDaysRangeProvider);
  final hours = ref.watch(businessHoursProvider);
  final closedDates = ref.watch(
    closedDatesBetweenProvider(range.from, range.to),
  );
  return combineAsync(
    [hours, closedDates],
    () => (
      hours: hours.requireValue,
      closedDays: range.pick(closedDates.requireValue),
    ),
  );
}

/// お店の画面の営業時間・臨時休業の部分を読み直す（「再試行」）。
/// 最終受付の注記に使う予約の決まりの設定（予約枠の間隔）も読み直す。
void retryHomeHours(WidgetRef ref) {
  final range = ref.read(homeClosedDaysRangeProvider);
  ref
    ..invalidate(bookingRulesProvider)
    ..invalidate(businessHoursProvider)
    ..invalidate(closedDatesBetweenProvider(range.from, range.to));
}

/// ホームの今日の空き時間を読み直す（「再試行」）。[today] は日本時間の今日。
/// 当日予約の締切（予約の決まりの設定）も読み直す。
void retryTodaySlotSources(WidgetRef ref, JstDate today) => ref
  ..invalidate(bookingRulesProvider)
  ..invalidate(businessHoursProvider)
  ..invalidate(todayClosedDatesSource(today))
  ..invalidate(assignedStaffMemberProvider)
  ..invalidate(occupiedSlotsOnProvider(today));
