import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:reservation_app/core/time/jst.dart';

/// 画面を開いたまま日本時間の日付が変わったときに、処理を呼ぶ mixin。
///
/// 「今日」から求める範囲（予約できる期間、ホームの休業日の範囲など）を、
/// 次の日本時間の 0:00 に求め直させるために使う。タイマーは画面が持ち、
/// 画面を閉じたら止める。
mixin DayChangeTimer<T extends StatefulWidget> on State<T> {
  Timer? _timer;

  /// [_timer] を、どの日のために仕掛けたか。
  JstDate? _timerFor;

  /// 今日が [today]（現在時刻は [now]）のとき、次の日本時間の 0:00 に
  /// [onDayChange] を呼ぶ。同じ [today] で何度呼んでも、仕掛けるのは 1 回だけ。
  /// 別の日で呼ぶと、前のタイマーを止めて仕掛け直す。
  void callOnDayChange({
    required JstDate today,
    required DateTime now,
    required VoidCallback onDayChange,
  }) {
    if (_timerFor == today) return;
    _timer?.cancel();
    _timerFor = today;
    final nextDay = today.addDays(1).at(const JstTime(0, 0));
    _timer = Timer(nextDay.difference(now), onDayChange);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
