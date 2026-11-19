import 'package:reservation_app/core/clock/clock.dart';

/// 固定の時刻を返す時計。
class FixedClock implements Clock {
  FixedClock(this.current);

  DateTime current;

  @override
  DateTime now() => current;
}
