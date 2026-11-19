import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/home/domain/upcoming_closed_days.dart';
import 'package:reservation_app/features/reservation/presentation/availability_providers.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/store_settings_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_providers.g.dart';

/// ホームに出す休業日の範囲（今日〜今日の 30 日後）。今日は時計から得る
/// （#33 技術的な決定 6）。ホームが開いている間は同じ値を使い、開いたまま
/// 日本時間の日付が変わったときは、ホームの画面がこれを読み直させる。
@riverpod
UpcomingClosedDays homeClosedDaysRange(Ref ref) =>
    UpcomingClosedDays.at(ref.watch(clockProvider).now());

/// ホームに出す休業日（今日〜今日の 30 日後、早い順）。
@Riverpod(retry: noRetry)
Stream<List<JstDate>> homeClosedDays(Ref ref) {
  final range = ref.watch(homeClosedDaysRangeProvider);
  return ref
      .watch(storeSettingsRepositoryProvider)
      .watchClosedDates(
        storeId: ref.watch(storeIdProvider),
        from: range.from,
        to: range.to,
      )
      .map(range.pick);
}

/// ホームの営業時間の部分に出すもの。
typedef HomeHours = ({BusinessHours hours, List<JstDate> closedDays});

/// ホームの営業時間の部分（曜日ごとの営業時間と、これからの休業日）。
///
/// 2 つを 1 つの部分として、まとめて読み込み中・失敗にする（#33 要件 15）。
/// どちらかが更新されると、表示も変わる（#33 要件 13）。
@riverpod
AsyncValue<HomeHours> homeHours(Ref ref) {
  final hours = ref.watch(businessHoursProvider);
  final closedDays = ref.watch(homeClosedDaysProvider);
  for (final value in <AsyncValue<Object?>>[hours, closedDays]) {
    // 再試行で読み直している間は、失敗ではなく読み込み中として扱う。
    if (value.hasError && !value.isLoading) {
      return AsyncError(value.error!, value.stackTrace ?? StackTrace.empty);
    }
  }
  if (!hours.hasValue ||
      !closedDays.hasValue ||
      hours.isLoading ||
      closedDays.isLoading) {
    return const AsyncLoading();
  }
  return AsyncData((
    hours: hours.requireValue,
    closedDays: closedDays.requireValue,
  ));
}

/// ホームの営業時間の部分を読み直す（「再試行」）。
void retryHomeHours(WidgetRef ref) => ref
  ..invalidate(businessHoursProvider)
  ..invalidate(homeClosedDaysProvider);
