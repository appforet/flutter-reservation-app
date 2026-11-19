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

  group('countAffectedByBusinessHoursChange（営業時間の保存）', () {
    test('変更によって新しくかかる、これからの予約済みの予約を数える', () {
      final reservations = [
        _reservation(_friday, const JstTime(17, 30), id: 'crosses'),
        _reservation(_friday, const JstTime(17, 0), id: 'endsAtClose'),
        _reservation(_saturday, const JstTime(18, 0), id: 'otherDay'),
      ];
      expect(
        countAffectedByBusinessHoursChange(
          reservations,
          before: _allOpen,
          after: _fridayHours(const JstTime(10, 0), const JstTime(18, 0)),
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
        countAffectedByBusinessHoursChange(
          reservations,
          before: _allOpen,
          after: _fridayHours(const JstTime(10, 0), const JstTime(18, 0)),
          now: _now,
        ),
        0,
      );
    });

    test('過去の予約（開始時刻が今より前）は数えない', () {
      // 今（木曜 9:00）より前の、木曜 8:00 の予約。木曜を定休日にする。
      const thursday = JstDate(2026, 11, 12);
      final hours = _allOpen.withDay(
        DateTime.thursday,
        DayHours.defaultClosed,
      );
      expect(
        countAffectedByBusinessHoursChange(
          [
            _reservation(thursday, const JstTime(8, 0), id: 'past'),
            // 今ちょうどに始まる予約も、もう始まっているので数えない。
            _reservation(thursday, const JstTime(9, 0), id: 'startsNow'),
            _reservation(thursday, const JstTime(9, 30), id: 'upcoming'),
          ],
          // 変更の前は、木曜も 7:00〜19:00 で営業していた（どの予約もかかっていない）。
          before: _allOpen.withDay(
            DateTime.thursday,
            const DayHours(
              isOpen: true,
              openTime: JstTime(7, 0),
              closeTime: JstTime(19, 0),
            ),
          ),
          after: hours,
          now: _now,
        ),
        1,
      );
    });

    test('変更の前からかかっていた予約は、この変更の対象として数えない', () {
      // 前から 18:00 までだった金曜の 18:00 の予約。終了時刻を 17:00 に縮めても、
      // この変更で新しくかかったのではない。
      final reservations = [
        _reservation(_friday, const JstTime(18, 0), id: 'alreadyOutside'),
        _reservation(_friday, const JstTime(16, 30), id: 'newlyOutside'),
      ];
      expect(
        countAffectedByBusinessHoursChange(
          reservations,
          before: _fridayHours(const JstTime(10, 0), const JstTime(18, 0)),
          after: _fridayHours(const JstTime(10, 0), const JstTime(17, 0)),
          now: _now,
        ),
        1,
      );
    });

    test('変えていなければ 0 件', () {
      expect(
        countAffectedByBusinessHoursChange(
          [_reservation(_friday, const JstTime(10, 0))],
          before: _allOpen,
          after: _allOpen,
          now: _now,
        ),
        0,
      );
    });
  });

  group('countAffectedByClosedDate（休業日の追加）', () {
    test('休業日にした日の、これからの予約済みの予約を数える', () {
      final reservations = [
        _reservation(_friday, const JstTime(10, 0), id: 'a'),
        _reservation(_friday, const JstTime(18, 0), id: 'b'),
        _reservation(_saturday, const JstTime(10, 0), id: 'otherDay'),
      ];
      expect(
        countAffectedByClosedDate(reservations, date: _friday, now: _now),
        2,
      );
    });

    test('キャンセル済みの予約は数えない', () {
      expect(
        countAffectedByClosedDate(
          [
            _reservation(
              _friday,
              const JstTime(10, 0),
              status: ReservationStatus.cancelled,
            ),
          ],
          date: _friday,
          now: _now,
        ),
        0,
      );
    });

    test('過去の予約（開始時刻が今より前）は数えない', () {
      const today = JstDate(2026, 11, 12);
      expect(
        countAffectedByClosedDate(
          [
            _reservation(today, const JstTime(8, 0), id: 'past'),
            _reservation(today, const JstTime(10, 0), id: 'upcoming'),
          ],
          date: today,
          now: _now,
        ),
        1,
      );
    });

    test('前の日の 23:30 に始まり、休業日にした日にまたがる予約はかかる', () {
      expect(
        countAffectedByClosedDate(
          [_reservation(const JstDate(2026, 11, 12), const JstTime(23, 30))],
          date: _friday,
          now: _now,
        ),
        1,
      );
    });

    test('休業日にした日の 0:00 ちょうどに終わる予約はかからない', () {
      expect(
        countAffectedByClosedDate(
          [_reservation(const JstDate(2026, 11, 12), const JstTime(23, 0))],
          date: _friday,
          now: _now,
        ),
        0,
      );
    });
  });
}
