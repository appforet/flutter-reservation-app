import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';

/// 同じ時刻に営業する曜日のまとまり（「月・火・水・金・土　10:00〜20:00」の 1 行）。
typedef WeeklyHoursGroup = ({
  List<int> weekdays,
  JstTime openTime,
  JstTime closeTime,
});

/// お店の画面の営業時間と定休日（docs/2-basic-design/design/ShopInfo.dc.html）。
///
/// 曜日ごとの営業時間を、同じ時刻の曜日で 1 行にまとめる。行は、月曜から数えて
/// 最初に出てくる曜日の順に並べる。営業しない曜日と、決まっていない曜日は定休日。
@immutable
class WeeklyHours {
  const WeeklyHours._({required this.groups, required this.closedWeekdays});

  factory WeeklyHours.of(BusinessHours hours) {
    final groups = <WeeklyHoursGroup>[];
    final closed = <int>[];
    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++) {
      final day = hours.onWeekday(weekday);
      if (day == null) {
        closed.add(weekday);
        continue;
      }
      final index = groups.indexWhere(
        (group) =>
            group.openTime == day.openTime && group.closeTime == day.closeTime,
      );
      if (index < 0) {
        groups.add((
          weekdays: [weekday],
          openTime: day.openTime,
          closeTime: day.closeTime,
        ));
      } else {
        groups[index].weekdays.add(weekday);
      }
    }
    return WeeklyHours._(groups: groups, closedWeekdays: closed);
  }

  /// 営業する曜日のまとまり。
  final List<WeeklyHoursGroup> groups;

  /// 定休日の曜日（`DateTime.monday`〜`DateTime.sunday`、月曜から順に）。
  final List<int> closedWeekdays;
}
