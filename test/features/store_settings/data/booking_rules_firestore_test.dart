import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';

// 予約の決まりの設定（`stores/{storeId}/settings/bookingRules`、#112 技術的な決定 1）の
// 読み書きの形。
void main() {
  group('読み込み（#112 要件 13・20）', () {
    test('4 つのフィールドを写す', () {
      expect(
        bookingRulesFromFirestore({
          'slotIntervalMinutes': 60,
          'bookingDaysAhead': 90,
          'sameDayCutoffHours': 3,
          'customerCancelDeadlineHour': 18,
        }),
        const BookingRules(
          slotIntervalMinutes: 60,
          bookingDaysAhead: 90,
          sameDayCutoffHours: 3,
          customerCancelDeadlineHour: 18,
        ),
      );
    });

    test('ドキュメントがなければ、既定の値（30・30・null・24）', () {
      expect(bookingRulesFromFirestore(null), BookingRules.defaults);
      expect(BookingRules.defaults.slotIntervalMinutes, 30);
      expect(BookingRules.defaults.bookingDaysAhead, 30);
      expect(BookingRules.defaults.sameDayCutoffHours, isNull);
      expect(BookingRules.defaults.customerCancelDeadlineHour, 24);
    });

    test('ないフィールドは既定の値（知らせない）', () {
      final invalid = <String>[];
      expect(
        bookingRulesFromFirestore({
          'customerCancelDeadlineHour': 12,
        }, onInvalid: invalid.add),
        BookingRules.defaults.copyWith(customerCancelDeadlineHour: 12),
      );
      expect(invalid, isEmpty);
    });

    test('選択肢の外の値・型の違う値は、そのフィールドだけ既定の値にして知らせる', () {
      final invalid = <String>[];
      expect(
        bookingRulesFromFirestore({
          'slotIntervalMinutes': 15,
          'bookingDaysAhead': '30',
          'sameDayCutoffHours': 4,
          'customerCancelDeadlineHour': 13,
        }, onInvalid: invalid.add),
        BookingRules.defaults,
      );
      expect(invalid, hasLength(4));
    });

    test('当日予約の締切の null は「受け付けない」として正しい値', () {
      final invalid = <String>[];
      expect(
        bookingRulesFromFirestore({
          'sameDayCutoffHours': null,
        }, onInvalid: invalid.add).sameDayCutoffHours,
        isNull,
      );
      expect(invalid, isEmpty);
    });

    test('サーバーで確かめた「ドキュメントなし」は、既定の値', () {
      expect(
        bookingRulesFromSnapshot(isFromCache: false, data: null),
        BookingRules.defaults,
      );
    });

    test('端末のキャッシュから流れた「ドキュメントなし」（オフライン）は、読めなかったことにする', () {
      expect(
        () => bookingRulesFromSnapshot(isFromCache: true, data: null),
        throwsA(isA<BookingRulesUnavailableException>()),
      );
    });
  });

  group('購読の流れ（PR #129 のレビュー）', () {
    /// [snapshots] を順に流し、届いた値とエラーを返す。
    Future<List<Object>> eventsOf(List<BookingRulesSnapshot> snapshots) async {
      final controller = StreamController<BookingRulesSnapshot>();
      final events = <Object>[];
      final subscription = bookingRulesFromSnapshots(
        controller.stream,
      ).listen(events.add, onError: events.add);
      snapshots.forEach(controller.add);
      await pumpEventQueue();
      await subscription.cancel();
      return events;
    }

    test('サーバーで「ドキュメントなし」と確かめたあとに、キャッシュから「なし」が届いても（通信が切れた）、既定の値のまま', () async {
      expect(
        await eventsOf([
          (isFromCache: false, data: null),
          (isFromCache: true, data: null),
        ]),
        [BookingRules.defaults, BookingRules.defaults],
      );
    });

    test('サーバーで確かめる前のキャッシュの「なし」は読めなかったことにし、そのあとサーバーの「なし」が届けば既定の値', () async {
      final events = await eventsOf([
        (isFromCache: true, data: null),
        (isFromCache: false, data: null),
      ]);

      expect(events.first, isA<BookingRulesUnavailableException>());
      expect(events.last, BookingRules.defaults);
    });

    test('サーバーから値を読んだあとに、キャッシュから「なし」が届いても、既定の値として扱う（エラーにしない）', () async {
      final events = await eventsOf([
        (isFromCache: false, data: {'customerCancelDeadlineHour': 18}),
        (isFromCache: true, data: null),
      ]);

      expect(events, [
        BookingRules.defaults.copyWith(customerCancelDeadlineHour: 18),
        BookingRules.defaults,
      ]);
    });

    test('購読ごとに、サーバーで確かめたかを覚える（別の購読の結果を持ち込まない）', () async {
      await eventsOf([(isFromCache: false, data: null)]);

      final events = await eventsOf([(isFromCache: true, data: null)]);

      expect(events.single, isA<BookingRulesUnavailableException>());
    });
  });

  test('書き込みは 4 つのフィールドをまとめて書く（当日予約の締切の null も書く）', () {
    expect(
      bookingRulesToFirestore(
        BookingRules.defaults.copyWith(customerCancelDeadlineHour: 15),
      ),
      {
        'slotIntervalMinutes': 30,
        'bookingDaysAhead': 30,
        'sameDayCutoffHours': null,
        'customerCancelDeadlineHour': 15,
      },
    );
  });

  test('キャンセル受付期限の選択肢は、前日12時〜前日24時', () {
    expect(BookingRules.customerCancelDeadlineHourOptions, [
      12,
      15,
      18,
      21,
      24,
    ]);
  });
}
