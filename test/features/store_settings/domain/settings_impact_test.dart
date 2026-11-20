import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/reservation.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/settings_impact.dart';

// 日本時間 2026-11-12（木）9:00。
final DateTime _now = const JstDate(2026, 11, 12).at(const JstTime(9, 0));

// 2026-11-13 は金曜、2026-11-14 は土曜。
const _friday = JstDate(2026, 11, 13);
const _saturday = JstDate(2026, 11, 14);

/// 月〜日、10:00〜19:00 で営業する。
final _allOpen = BusinessHours(
  byWeekday: {
    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++)
      weekday: const DayHours(
        isOpen: true,
        openTime: JstTime(10, 0),
        closeTime: JstTime(19, 0),
      ),
  },
);

Reservation _reservation(
  JstDate date,
  JstTime start, {
  int durationMinutes = 60,
  ReservationStatus status = ReservationStatus.booked,
  String id = 'r',
}) => Reservation(
  id: id,
  menuName: '全身整体',
  durationMinutes: durationMinutes,
  priceYen: 6000,
  startAt: date.at(start),
  status: status,
);

/// 金曜の営業時間だけを、[open]〜[close] にしたもの。
BusinessHours _fridayHours(JstTime open, JstTime close) => _allOpen.withDay(
  DateTime.friday,
  DayHours(isOpen: true, openTime: open, closeTime: close),
);

void main() {
  group('isOutsideBusinessHours（営業時間の外・定休日にかかるか）', () {
    test('営業時間の中に収まる予約はかからない', () {
      expect(
        isOutsideBusinessHours(
          _reservation(_friday, const JstTime(10, 0)),
          _allOpen,
        ),
        isFalse,
      );
    });

    test('終了時刻ちょうどに終わる予約はかからない', () {
      // 17:00〜18:00 の予約。終了時刻を 18:00 にする。
      expect(
        isOutsideBusinessHours(
          _reservation(_friday, const JstTime(17, 0)),
          _fridayHours(const JstTime(10, 0), const JstTime(18, 0)),
        ),
        isFalse,
      );
    });

    test('終了時刻をまたぐ予約はかかる', () {
      // 17:30〜18:30 の予約。終了時刻を 18:00 にする。
      expect(
        isOutsideBusinessHours(
          _reservation(_friday, const JstTime(17, 30)),
          _fridayHours(const JstTime(10, 0), const JstTime(18, 0)),
        ),
        isTrue,
      );
    });

    test('終了時刻のあとに始まる予約はかかる', () {
      expect(
        isOutsideBusinessHours(
          _reservation(_friday, const JstTime(18, 0)),
          _fridayHours(const JstTime(10, 0), const JstTime(18, 0)),
        ),
        isTrue,
      );
    });

    test('開始時刻より前に始まる予約はかかる', () {
      // 10:00〜11:00 の予約。開始時刻を 10:30 にする。
      expect(
        isOutsideBusinessHours(
          _reservation(_friday, const JstTime(10, 0)),
          _fridayHours(const JstTime(10, 30), const JstTime(19, 0)),
        ),
        isTrue,
      );
    });

    test('開始時刻ちょうどに始まる予約はかからない', () {
      expect(
        isOutsideBusinessHours(
          _reservation(_friday, const JstTime(10, 30)),
          _fridayHours(const JstTime(10, 30), const JstTime(19, 0)),
        ),
        isFalse,
      );
    });

    test('定休日にした曜日の予約はかかる', () {
      final hours = _allOpen.withDay(
        DateTime.friday,
        DayHours.defaultClosed,
      );
      expect(
        isOutsideBusinessHours(
          _reservation(_friday, const JstTime(10, 0)),
          hours,
        ),
        isTrue,
      );
      // 定休日にしていない曜日（土曜）の予約はかからない。
      expect(
        isOutsideBusinessHours(
          _reservation(_saturday, const JstTime(10, 0)),
          hours,
        ),
        isFalse,
      );
    });
  });

  group('isOnClosedDate（休業日にかかるか）', () {
    test('その日の予約はかかる。別の日の予約はかからない', () {
      expect(
        isOnClosedDate(_reservation(_friday, const JstTime(10, 0)), _friday),
        isTrue,
      );
      expect(
        isOnClosedDate(_reservation(_saturday, const JstTime(10, 0)), _friday),
        isFalse,
      );
    });

    test('前の日の 23:30 に始まり、その日にまたがる予約はかかる', () {
      expect(
        isOnClosedDate(
          _reservation(const JstDate(2026, 11, 12), const JstTime(23, 30)),
          _friday,
        ),
        isTrue,
      );
    });

    test('その日の 0:00 ちょうどに終わる予約はかからない', () {
      expect(
        isOnClosedDate(
          _reservation(const JstDate(2026, 11, 12), const JstTime(23, 0)),
          _friday,
        ),
        isFalse,
      );
    });
  });

  group('countNewlyAffected（営業時間の保存）', () {
    /// 休業日のない、営業時間 [hours] の設定。
    StoreSchedule hoursOnly(BusinessHours hours) =>
        (hours: hours, closedDates: const {});

    test('変更によって新しくかかる、これからの予約済みの予約を数える', () {
      final reservations = [
        _reservation(_friday, const JstTime(17, 30), id: 'crosses'),
        _reservation(_friday, const JstTime(17, 0), id: 'endsAtClose'),
        _reservation(_saturday, const JstTime(18, 0), id: 'otherDay'),
      ];
      expect(
        countNewlyAffected(
          reservations,
          before: hoursOnly(_allOpen),
          after: hoursOnly(
            _fridayHours(const JstTime(10, 0), const JstTime(18, 0)),
          ),
          now: _now,
        ),
        1,
      );
    });

    test('キャンセル済みの予約は数えない', () {
      final reservations = [
        _reservation(
          _friday,
          const JstTime(18, 0),
          status: ReservationStatus.cancelled,
        ),
      ];
      expect(
        countNewlyAffected(
          reservations,
          before: hoursOnly(_allOpen),
          after: hoursOnly(
            _fridayHours(const JstTime(10, 0), const JstTime(18, 0)),
          ),
          now: _now,
        ),
        0,
      );
    });

    test('過去の予約（開始時刻が今より前）は数えない', () {
      // 今（木曜 9:00）より前の、木曜 8:00 の予約。木曜を定休日にする。
      const thursday = JstDate(2026, 11, 12);
      expect(
        countNewlyAffected(
          [
            _reservation(thursday, const JstTime(8, 0), id: 'past'),
            // 今ちょうどに始まる予約も、もう始まっているので数えない。
            _reservation(thursday, const JstTime(9, 0), id: 'startsNow'),
            _reservation(thursday, const JstTime(9, 30), id: 'upcoming'),
          ],
          // 変更の前は、木曜も 7:00〜19:00 で営業していた（どの予約もかかっていない）。
          before: hoursOnly(
            _allOpen.withDay(
              DateTime.thursday,
              const DayHours(
                isOpen: true,
                openTime: JstTime(7, 0),
                closeTime: JstTime(19, 0),
              ),
            ),
          ),
          after: hoursOnly(
            _allOpen.withDay(DateTime.thursday, DayHours.defaultClosed),
          ),
          now: _now,
        ),
        1,
      );
    });

    test('変更の前から営業時間の外だった予約は、この変更の対象として数えない', () {
      // 前から 18:00 までだった金曜の 18:00 の予約。終了時刻を 17:00 に縮めても、
      // この変更で新しくかかったのではない。
      final reservations = [
        _reservation(_friday, const JstTime(18, 0), id: 'alreadyOutside'),
        _reservation(_friday, const JstTime(16, 30), id: 'newlyOutside'),
      ];
      expect(
        countNewlyAffected(
          reservations,
          before: hoursOnly(
            _fridayHours(const JstTime(10, 0), const JstTime(18, 0)),
          ),
          after: hoursOnly(
            _fridayHours(const JstTime(10, 0), const JstTime(17, 0)),
          ),
          now: _now,
        ),
        1,
      );
    });

    test('休業日の日の予約は、その曜日を定休日にしても数えない', () {
      final reservations = [
        _reservation(_friday, const JstTime(10, 0), id: 'onClosedDate'),
        _reservation(
          const JstDate(2026, 11, 20),
          const JstTime(10, 0),
          id: 'nextFriday',
        ),
      ];
      expect(
        countNewlyAffected(
          reservations,
          before: (hours: _allOpen, closedDates: {_friday}),
          after: (
            hours: _allOpen.withDay(DateTime.friday, DayHours.defaultClosed),
            closedDates: {_friday},
          ),
          now: _now,
        ),
        1,
      );
    });

    test('変えていなければ 0 件', () {
      expect(
        countNewlyAffected(
          [_reservation(_friday, const JstTime(10, 0))],
          before: hoursOnly(_allOpen),
          after: hoursOnly(_allOpen),
          now: _now,
        ),
        0,
      );
    });
  });

  group('countNewlyAffected（休業日の追加）', () {
    /// 営業時間 [hours]（既定は月〜日 10:00〜19:00）で、[date] を休業日に追加する前後。
    ({StoreSchedule before, StoreSchedule after}) addClosedDate(
      JstDate date, {
      BusinessHours? hours,
      Set<JstDate> closedDates = const {},
    }) => (
      before: (hours: hours ?? _allOpen, closedDates: closedDates),
      after: (hours: hours ?? _allOpen, closedDates: {...closedDates, date}),
    );

    int count(
      List<Reservation> reservations,
      ({StoreSchedule before, StoreSchedule after}) change,
    ) => countNewlyAffected(
      reservations,
      before: change.before,
      after: change.after,
      now: _now,
    );

    test('休業日にした日の、これからの予約済みの予約を数える', () {
      final reservations = [
        _reservation(_friday, const JstTime(10, 0), id: 'a'),
        _reservation(_friday, const JstTime(17, 0), id: 'b'),
        _reservation(_saturday, const JstTime(10, 0), id: 'otherDay'),
      ];
      expect(count(reservations, addClosedDate(_friday)), 2);
    });

    test('キャンセル済みの予約は数えない', () {
      final reservations = [
        _reservation(
          _friday,
          const JstTime(10, 0),
          status: ReservationStatus.cancelled,
        ),
      ];
      expect(count(reservations, addClosedDate(_friday)), 0);
    });

    test('過去の予約（開始時刻が今より前）は数えない', () {
      const today = JstDate(2026, 11, 12);
      final hours = _allOpen.withDay(
        DateTime.thursday,
        const DayHours(
          isOpen: true,
          openTime: JstTime(7, 0),
          closeTime: JstTime(19, 0),
        ),
      );
      final reservations = [
        _reservation(today, const JstTime(8, 0), id: 'past'),
        _reservation(today, const JstTime(10, 0), id: 'upcoming'),
      ];
      expect(count(reservations, addClosedDate(today, hours: hours)), 1);
    });

    test('すでに営業時間の外・定休日だった予約は数えない', () {
      final reservations = [
        // 金曜は 18:00 まで。18:00 からの予約はすでに営業時間の外。
        _reservation(_friday, const JstTime(18, 0), id: 'alreadyOutside'),
        _reservation(_friday, const JstTime(10, 0), id: 'inside'),
      ];
      final hours = _fridayHours(const JstTime(10, 0), const JstTime(18, 0));
      expect(count(reservations, addClosedDate(_friday, hours: hours)), 1);

      // 定休日の曜日を休業日にしても、新しくかかる予約はない。
      final closedFriday = _allOpen.withDay(
        DateTime.friday,
        DayHours.defaultClosed,
      );
      expect(
        count(reservations, addClosedDate(_friday, hours: closedFriday)),
        0,
      );
    });

    test('すでに休業日の日をもう一度選んでも数えない', () {
      final reservations = [_reservation(_friday, const JstTime(10, 0))];
      expect(
        count(reservations, addClosedDate(_friday, closedDates: {_friday})),
        0,
      );
    });
  });
}
