import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/home/domain/upcoming_closed_days.dart';
import 'package:reservation_app/features/home/presentation/home_format.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

import '../../../support/fixed_clock.dart';

void main() {
  // 日本時間 2026-11-12（木）9:00。
  final clock = FixedClock(DateTime.utc(2026, 11, 12));

  group('ホームの休業日の行（今日から 30 日後まで、#33 技術的な決定 6）', () {
    test('今日と 30 日後ちょうどは入り、昨日と 31 日後は入らない', () {
      final days = UpcomingClosedDays.at(clock.now());

      expect(days.from, const JstDate(2026, 11, 12));
      expect(days.to, const JstDate(2026, 12, 12));
      expect(
        days.pick({
          const JstDate(2026, 11, 11), // 昨日
          const JstDate(2026, 11, 12), // 今日
          const JstDate(2026, 12, 12), // 30 日後
          const JstDate(2026, 12, 13), // 31 日後
        }),
        [const JstDate(2026, 11, 12), const JstDate(2026, 12, 12)],
      );
    });

    test('早い順に並べる', () {
      expect(
        UpcomingClosedDays.at(clock.now()).pick({
          const JstDate(2026, 12, 1),
          const JstDate(2026, 11, 25),
          const JstDate(2026, 11, 30),
        }),
        [
          const JstDate(2026, 11, 25),
          const JstDate(2026, 11, 30),
          const JstDate(2026, 12, 1),
        ],
      );
    });

    test('該当する休業日がないときは、何も出さない', () {
      final days = UpcomingClosedDays.at(clock.now());

      expect(days.pick({}), isEmpty);
      expect(days.pick({const JstDate(2026, 12, 13)}), isEmpty);
    });

    test('今日は、現在時刻の日本時間の日付で決まる（端末のタイムゾーンに依存しない）', () {
      // 日本時間 2026-11-13 0:00 は UTC では 11-12 15:00。
      final now = DateTime.utc(2026, 11, 12, 15);

      expect(UpcomingClosedDays.at(now).from, const JstDate(2026, 11, 13));
      expect(
        UpcomingClosedDays.at(now.toLocal()).from,
        const JstDate(2026, 11, 13),
      );
      expect(
        UpcomingClosedDays.at(DateTime.utc(2026, 11, 12, 14, 59)).from,
        const JstDate(2026, 11, 12),
      );
    });

    test('1 日 1 行を「11月25日（水）はお休みです」の形で出す', () {
      final l10n = lookupAppLocalizations(const Locale('ja'));

      expect(
        l10n.closedDayNoticeOf(const JstDate(2026, 11, 25)),
        '11月25日（水）はお休みです',
      );
      expect(
        l10n.closedDayNoticeOf(const JstDate(2026, 12, 6)),
        '12月6日（日）はお休みです',
      );
    });
  });
}
