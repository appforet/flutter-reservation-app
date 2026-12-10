import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

DayHours _open(JstTime openTime, JstTime closeTime) =>
    DayHours(isOpen: true, openTime: openTime, closeTime: closeTime);

void main() {
  group('DayHours.canSave（終了時刻が開始時刻より後でなければ保存できない）', () {
    test('終了が開始の 30 分後なら保存できる', () {
      expect(_open(const JstTime(10, 0), const JstTime(10, 30)).canSave, true);
    });

    test('終了が開始と同じなら保存できない', () {
      expect(_open(const JstTime(10, 0), const JstTime(10, 0)).canSave, false);
    });

    test('終了が開始より前なら保存できない', () {
      expect(_open(const JstTime(10, 0), const JstTime(9, 30)).canSave, false);
    });

    test('定休日なら、時刻の前後にかかわらず保存できる', () {
      const closed = DayHours(
        isOpen: false,
        openTime: JstTime(19, 0),
        closeTime: JstTime(10, 0),
      );
      expect(closed.canSave, true);
    });

    test('定休日なら、30 分単位でない時刻でも保存できる（定休日の時刻は使わない。ルールと同じ条件）', () {
      const closed = DayHours(
        isOpen: false,
        openTime: JstTime(10, 15),
        closeTime: JstTime(18, 45),
      );
      expect(closed.canSave, true);
      // 営業する日にすると、その時刻のままでは保存できない。
      expect(closed.copyWith(isOpen: true).canSave, false);
    });

    test('30 分単位でない時刻は保存できない', () {
      expect(_open(const JstTime(10, 15), const JstTime(19, 0)).canSave, false);
      expect(_open(const JstTime(10, 0), const JstTime(18, 45)).canSave, false);
    });
  });

  group('BusinessHours.canSave', () {
    test('月〜日がすべて保存できるなら保存できる', () {
      expect(BusinessHours.editable(BusinessHours.allClosed).canSave, true);
    });

    test('1 つの曜日でも保存できないなら保存できない', () {
      final hours = BusinessHours.editable(BusinessHours.allClosed).withDay(
        DateTime.wednesday,
        _open(const JstTime(12, 0), const JstTime(12, 0)),
      );
      expect(hours.canSave, false);
    });

    test('曜日が欠けていると保存できない', () {
      expect(BusinessHours.allClosed.canSave, false);
    });
  });

  group('BusinessHours.editable', () {
    test('決まっていない曜日を、定休日・既定の時刻（10:00〜19:00）で埋める', () {
      final hours = BusinessHours.editable(
        BusinessHours(
          byWeekday: {
            DateTime.tuesday: _open(const JstTime(9, 0), const JstTime(18, 0)),
          },
        ),
      );

      expect(hours.byWeekday.keys, [1, 2, 3, 4, 5, 6, 7]);
      expect(
        hours.byWeekday[DateTime.tuesday],
        _open(const JstTime(9, 0), const JstTime(18, 0)),
      );
      final monday = hours.byWeekday[DateTime.monday]!;
      expect(monday.isOpen, false);
      expect(monday.openTime, const JstTime(10, 0));
      expect(monday.closeTime, const JstTime(19, 0));
    });
  });

  group('businessHoursTimeOptions（30 分単位の時刻の選択肢）', () {
    test('0:00 から 23:30 まで 30 分ごとの 48 個', () {
      expect(businessHoursTimeOptions, hasLength(48));
      expect(businessHoursTimeOptions.first, const JstTime(0, 0));
      expect(businessHoursTimeOptions[1], const JstTime(0, 30));
      expect(businessHoursTimeOptions.last, const JstTime(23, 30));
    });
  });

  group('DayHours.sameAs（画面と保存で同じ営業時間か）', () {
    test('定休日どうしは、時刻が違っても同じ', () {
      expect(
        DayHours.defaultClosed.sameAs(
          const DayHours(
            isOpen: false,
            openTime: JstTime(11, 0),
            closeTime: JstTime(18, 0),
          ),
        ),
        isTrue,
      );
    });

    test('営業する日は、時刻まで同じときだけ同じ。営業と定休日は違う', () {
      final open = _open(const JstTime(10, 0), const JstTime(19, 0));
      expect(
        open.sameAs(_open(const JstTime(10, 0), const JstTime(19, 0))),
        isTrue,
      );
      expect(
        open.sameAs(_open(const JstTime(11, 0), const JstTime(19, 0))),
        isFalse,
      );
      expect(open.sameAs(DayHours.defaultClosed), isFalse);
      expect(DayHours.defaultClosed.sameAs(open), isFalse);
    });
  });
}
