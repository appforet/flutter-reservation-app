import 'dart:async';

import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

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

/// 手書きの偽物の店舗設定。営業時間・休業日・予約の決まりを流し直せる。
///
/// 書き込みは、購読している全員に新しい値を流す（スタッフの保存が、お客さんの
/// 日時選択にすぐ届くことの再現）。
class FakeStoreSettingsRepository implements StoreSettingsRepository {
  FakeStoreSettingsRepository({
    BusinessHours? hours,
    Set<JstDate> closedDates = const {},
    BookingRules rules = BookingRules.defaults,
  }) : businessHours = FakeValueStream(hours ?? seedBusinessHours),
       closed = FakeValueStream(closedDates),
       bookingRules = FakeValueStream(rules);

  final FakeValueStream<BusinessHours> businessHours;
  final FakeValueStream<Set<JstDate>> closed;

  /// 予約の決まりの設定。`error` を入れると、購読と 1 回の読み込み（[fetchBookingRules]）
  /// の両方が失敗する。
  final FakeValueStream<BookingRules> bookingRules;

  /// [fetchBookingRules] が呼ばれた回数。
  int bookingRulesFetchCount = 0;

  /// 呼ばれた書き込みの記録（`saveBusinessHours` など）。
  final writes = <String>[];

  /// 次の書き込みで投げるエラー（ふつうは [WriteException]）。投げたときは、値を変えない。
  Exception? nextWriteError;

  /// 書き込みを止めておくための仕掛け。完了させるまで書き込みが終わらない。
  Completer<void>? writeGate;

  @override
  Stream<BusinessHours> watchBusinessHours({required String storeId}) =>
      businessHours.stream();

  @override
  Stream<BookingRules> watchBookingRules({required String storeId}) =>
      bookingRules.stream();

  @override
  Future<BookingRules> fetchBookingRules({required String storeId}) {
    bookingRulesFetchCount++;
    final error = bookingRules.error;
    if (error != null) return Future.error(error);
    return Future.value(bookingRules.value);
  }

  @override
  Future<void> saveBookingRules({
    required String storeId,
    required BookingRules rules,
  }) async {
    await _write('saveBookingRules');
    bookingRules.emit(rules);
  }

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

  @override
  Stream<Set<JstDate>> watchClosedDatesFrom({
    required String storeId,
    required JstDate from,
  }) => closed.stream().map(
    (dates) => {
      for (final date in dates)
        if (!date.isBefore(from)) date,
    },
  );

  @override
  Future<void> saveBusinessHours({
    required String storeId,
    required BusinessHours hours,
  }) async {
    await _write('saveBusinessHours');
    businessHours.emit(hours);
  }

  @override
  Future<void> addClosedDate({
    required String storeId,
    required JstDate date,
  }) async {
    await _write('addClosedDate:${date.toIsoString()}');
    closed.emit({...closed.value, date});
  }

  @override
  Future<void> removeClosedDate({
    required String storeId,
    required JstDate date,
  }) async {
    await _write('removeClosedDate:${date.toIsoString()}');
    closed.emit({...closed.value}..remove(date));
  }

  Future<void> _write(String call) async {
    writes.add(call);
    await writeGate?.future;
    final error = nextWriteError;
    if (error != null) {
      nextWriteError = null;
      throw error;
    }
  }
}
