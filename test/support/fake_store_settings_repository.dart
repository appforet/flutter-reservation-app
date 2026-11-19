import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/store_settings_repository.dart';

import 'fake_value_stream.dart';

/// 月曜は定休日、火〜日は 10:00〜19:00（初期データと同じ）。
final seedBusinessHours = BusinessHours(
  byWeekday: {
    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++)
      weekday: DayHours(
        isOpen: weekday != DateTime.monday,
        openTime: const JstTime(10, 0),
        closeTime: const JstTime(19, 0),
      ),
  },
);

/// 手書きの偽物の店舗設定。営業時間と休業日を流し直せる。
class FakeStoreSettingsRepository implements StoreSettingsRepository {
  FakeStoreSettingsRepository({
    BusinessHours? hours,
    Set<JstDate> closedDates = const {},
  }) : businessHours = FakeValueStream(hours ?? seedBusinessHours),
       closed = FakeValueStream(closedDates);

  final FakeValueStream<BusinessHours> businessHours;
  final FakeValueStream<Set<JstDate>> closed;

  @override
  Stream<BusinessHours> watchBusinessHours({required String storeId}) =>
      businessHours.stream();

  @override
  Stream<Set<JstDate>> watchClosedDates({
    required String storeId,
    required JstDate from,
    required JstDate to,
  }) => closed.stream().map(
    (dates) => {
      for (final date in dates)
        if (!date.isBefore(from) && !date.isAfter(to)) date,
    },
  );
}
