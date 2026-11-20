import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:reservation_app/core/time/jst.dart';

/// 画面を開いたまま、表示を求め直す時刻になったときと、アプリが前面に戻ったときに
/// 描き直す mixin（お客さんの予約一覧とスタッフの予約一覧）。
///
/// [scheduleRefresh] を build から呼ぶ。描き直す時刻は、渡した `deadline`（次の予約の
/// 開始時刻など）と、次の日本時間の 0:00 の早いほう。同じ時刻で何度呼んでも、
/// タイマーを仕掛けるのは 1 回だけ。タイマーとリスナーは、画面を閉じたら止める。
mixin RefreshTimer<T extends StatefulWidget> on State<T> {
  /// 開いている間に、表示を求め直す時刻に描き直すためのタイマー。
  Timer? _refreshTimer;

  /// [_refreshTimer] を、どの時刻のために仕掛けたか。
  DateTime? _refreshAt;

  /// アプリが前面に戻ったことを知るためのもの。
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Android では、端末のスリープ中に Timer が進まない。前面に戻ったら、その時点の
    // 時刻で描き直し、タイマーも仕掛け直す。
    _lifecycle = AppLifecycleListener(onResume: _refreshNow);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _refreshTimer?.cancel();
    super.dispose();
  }

  /// いまの時刻で描き直し、次に描き直す時刻を求め直させる。
  void _refreshNow() {
    if (!mounted) return;
    setState(() => _refreshAt = null);
  }

  /// 現在時刻が [now] のとき、[deadline] と次の日本時間の 0:00 の早いほうに描き直す。
  void scheduleRefresh({required DateTime now, DateTime? deadline}) {
    final nextDay = JstDate.fromInstant(
      now,
    ).addDays(1).at(const JstTime(0, 0));
    final at = deadline != null && deadline.isBefore(nextDay)
        ? deadline
        : nextDay;
    if (_refreshAt == at) return;
    _refreshTimer?.cancel();
    _refreshAt = at;
    // 鳴ったら、仕掛けた時刻を忘れてから描き直す。Timer は端末の時刻合わせの影響を
    // 受けない時計で動くので、時計（clockProvider）ではまだ [at] の少し前のことがある。
    // そのときも同じ [at] にタイマーを仕掛け直し、描き直しが止まらないようにする。
    _refreshTimer = Timer(at.difference(now), _refreshNow);
  }
}
