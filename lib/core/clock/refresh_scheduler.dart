import 'dart:async';

import 'package:reservation_app/core/time/jst.dart';

/// 開いたまま、表示を求め直す時刻になったときに [onRefresh] を呼ぶタイマー。
/// ViewModel が持つ（#202 要件 18）。`State` の mixin（`RefreshTimer`）と同じ時刻と
/// 条件で鳴らす。
///
/// ViewModel は、表示する値を求めるたびに [schedule] を呼ぶ。求め直す時刻は、渡した
/// `deadline`（キャンセル受付期限・開始時刻など）と、次の日本時間の 0:00 の早いほう。
/// `deadline` を渡さなければ、日が変わったときだけ呼ぶ（`DayChangeTimer` の代わり）。
/// 同じ時刻で何度呼んでも、タイマーを仕掛けるのは 1 回だけ。
///
/// ViewModel の `build` で、次の 3 つをつなぐ。
///
/// - `ref.onDispose(scheduler.cancel)`: 破棄のときと、`build` が走り直すとき。
/// - `ref.onCancel(scheduler.pause)`: 画面を閉じて（最後の購読がなくなって）から、
///   自動で破棄されるまでの間も、タイマーを残さない（ウィジェットテストは、タイマーが
///   残っていると落ちる）。見えていない画面の購読が止まっている間も、鳴らさない。
/// - `ref.onResume(() => scheduler.resume(now: ...))`: また購読されたら、覚えている
///   時刻に仕掛け直す。止めている間にその時刻を過ぎていたら、すぐ呼ぶ。
///
/// アプリが前面に戻ったことは、画面が受けて、ViewModel の操作を呼ぶ（#202 要件 18）。
class RefreshScheduler {
  RefreshScheduler({required this.onRefresh});

  /// 表示を求め直す時刻になったときに呼ぶ。
  final void Function() onRefresh;

  /// 表示を求め直す時刻に鳴らすタイマー。
  Timer? _timer;

  /// [_timer] を、どの時刻のために仕掛けたか。
  DateTime? _refreshAt;

  /// 最後に [schedule] で求めた、呼ぶ時刻（[resume] で仕掛け直すため）。
  /// [schedule] を呼んでいない、または [cancel] で忘れたときは `null`。
  DateTime? _scheduledAt;

  /// [pause] で止めている間か。この間は [schedule] で時刻を覚えるだけで、仕掛けない。
  bool _paused = false;

  /// 現在時刻が [now] のとき、[deadline] と次の日本時間の 0:00 の早いほうに
  /// [onRefresh] を呼ぶ。
  void schedule({required DateTime now, DateTime? deadline}) {
    final nextDay = JstDate.fromInstant(
      now,
    ).addDays(1).at(const JstTime(0, 0));
    final at = deadline != null && deadline.isBefore(nextDay)
        ? deadline
        : nextDay;
    _scheduledAt = at;
    if (_paused) return;
    _arm(at, now: now);
  }

  /// 現在時刻が [now] のとき、[at] に [onRefresh] を呼ぶ。
  void _arm(DateTime at, {required DateTime now}) {
    if (_refreshAt == at) return;
    _timer?.cancel();
    _refreshAt = at;
    // 鳴ったら、仕掛けた時刻を忘れてから呼ぶ。Timer は端末の時刻合わせの影響を
    // 受けない時計で動くので、時計（clockProvider）ではまだ [at] の少し前のことがある。
    // そのときも同じ [at] にタイマーを仕掛け直し、求め直しが止まらないようにする。
    _timer = Timer(at.difference(now), () {
      _refreshAt = null;
      onRefresh();
    });
  }

  /// タイマーを止め、仕掛けた時刻と覚えている時刻を忘れる。次の [schedule] で、同じ時刻
  /// でも仕掛け直す。
  void cancel() {
    _stop();
    _scheduledAt = null;
  }

  /// [resume] まで、タイマーを止める。呼ぶ時刻は覚えておく。
  void pause() {
    _paused = true;
    _stop();
  }

  /// [pause] で止めたタイマーを、現在時刻 [now] で、覚えている時刻に仕掛け直す。
  /// もう過ぎていたら、すぐ [onRefresh] を呼ぶ。
  void resume({required DateTime now}) {
    _paused = false;
    final at = _scheduledAt;
    if (at != null) _arm(at, now: now);
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    _refreshAt = null;
  }
}
