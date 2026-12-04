// ViewModel から使う、表示を求め直すタイマーの単体テスト（#202 要件 18、技術的な決定 8）。
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/refresh_scheduler.dart';

/// 日本時間 2026-11-12（木）14:00。
final DateTime _now = DateTime.parse('2026-11-12T14:00:00+09:00');

/// 次の日本時間の 0:00（2026-11-13）。
final DateTime _nextDay = DateTime.parse('2026-11-13T00:00:00+09:00');

void main() {
  test('deadline がなければ、次の日本時間の 0:00 に呼ぶ', () {
    fakeAsync((async) {
      var calls = 0;
      RefreshScheduler(onRefresh: () => calls++).schedule(now: _now);

      async.elapse(_nextDay.difference(_now) - const Duration(seconds: 1));
      expect(calls, 0);
      async.elapse(const Duration(seconds: 1));
      expect(calls, 1);
    });
  });

  test('deadline が次の 0:00 より前なら、deadline に呼ぶ', () {
    fakeAsync((async) {
      var calls = 0;
      RefreshScheduler(onRefresh: () => calls++).schedule(
        now: _now,
        deadline: DateTime.parse('2026-11-12T18:00:00+09:00'),
      );

      async.elapse(const Duration(hours: 4) - const Duration(seconds: 1));
      expect(calls, 0);
      async.elapse(const Duration(seconds: 1));
      expect(calls, 1);
    });
  });

  test('deadline が次の 0:00 より後なら、次の 0:00 に呼ぶ', () {
    fakeAsync((async) {
      var calls = 0;
      RefreshScheduler(onRefresh: () => calls++).schedule(
        now: _now,
        deadline: DateTime.parse('2026-11-13T10:00:00+09:00'),
      );

      async.elapse(_nextDay.difference(_now));
      expect(calls, 1);
    });
  });

  test('同じ時刻で何度呼んでも、仕掛けるのは 1 回だけ', () {
    fakeAsync((async) {
      var calls = 0;
      final scheduler = RefreshScheduler(onRefresh: () => calls++);
      final deadline = DateTime.parse('2026-11-12T18:00:00+09:00');

      scheduler
        ..schedule(now: _now, deadline: deadline)
        // 1 時間あとに同じ時刻でもう一度呼んでも、仕掛け直さない（鳴るのは 18:00 の 1 回）。
        ..schedule(now: _now.add(const Duration(hours: 1)), deadline: deadline);
      expect(async.pendingTimers, hasLength(1));

      async.elapse(const Duration(hours: 4));
      expect(calls, 1);
    });
  });

  test('別の時刻で呼ぶと、前のタイマーを止めて仕掛け直す', () {
    fakeAsync((async) {
      var calls = 0;
      RefreshScheduler(onRefresh: () => calls++)
        ..schedule(
          now: _now,
          deadline: DateTime.parse('2026-11-12T18:00:00+09:00'),
        )
        ..schedule(
          now: _now,
          deadline: DateTime.parse('2026-11-12T20:00:00+09:00'),
        );
      expect(async.pendingTimers, hasLength(1));

      async.elapse(const Duration(hours: 4));
      expect(calls, 0);
      async.elapse(const Duration(hours: 2));
      expect(calls, 1);
    });
  });

  test('鳴ったときに時計がまだ少し前でも、同じ時刻に仕掛け直して止まらない', () {
    fakeAsync((async) {
      var calls = 0;
      late RefreshScheduler scheduler;
      final deadline = DateTime.parse('2026-11-12T18:00:00+09:00');
      // 時計は、鳴ったときに 1 秒だけ遅れている。
      var clockNow = _now;
      scheduler = RefreshScheduler(
        onRefresh: () {
          calls++;
          // 呼ばれた先（ViewModel）が、時計の時刻で求め直して、同じ時刻で呼ぶ。
          scheduler.schedule(now: clockNow, deadline: deadline);
        },
      )..schedule(now: _now, deadline: deadline);

      clockNow = deadline.subtract(const Duration(seconds: 1));
      async.elapse(const Duration(hours: 4));
      expect(calls, 1);
      expect(async.pendingTimers, hasLength(1));

      async.elapse(const Duration(seconds: 1));
      expect(calls, 2);
    });
  });

  test('cancel で止める。そのあと同じ時刻で呼ぶと、また仕掛ける', () {
    fakeAsync((async) {
      var calls = 0;
      final scheduler = RefreshScheduler(onRefresh: () => calls++)
        ..schedule(now: _now)
        ..cancel();

      expect(async.pendingTimers, isEmpty);
      async.elapse(const Duration(days: 1));
      expect(calls, 0);

      scheduler.schedule(now: _now.add(const Duration(days: 1)));
      expect(async.pendingTimers, hasLength(1));
    });
  });

  test('pause で止め、その間の schedule は覚えるだけで仕掛けない', () {
    fakeAsync((async) {
      var calls = 0;
      final scheduler = RefreshScheduler(onRefresh: () => calls++)
        ..schedule(now: _now)
        ..pause();
      expect(async.pendingTimers, isEmpty);

      scheduler.schedule(
        now: _now,
        deadline: DateTime.parse('2026-11-12T18:00:00+09:00'),
      );
      expect(async.pendingTimers, isEmpty);
      async.elapse(const Duration(days: 1));
      expect(calls, 0);
    });
  });

  test('resume で、覚えている時刻に仕掛け直す', () {
    fakeAsync((async) {
      var calls = 0;
      RefreshScheduler(onRefresh: () => calls++)
        ..schedule(
          now: _now,
          deadline: DateTime.parse('2026-11-12T18:00:00+09:00'),
        )
        ..pause()
        // 1 時間後（15:00）に戻った。18:00 まで、あと 3 時間。
        ..resume(now: _now.add(const Duration(hours: 1)));

      async.elapse(const Duration(hours: 3) - const Duration(seconds: 1));
      expect(calls, 0);
      async.elapse(const Duration(seconds: 1));
      expect(calls, 1);
    });
  });

  test('止めている間に覚えている時刻（次の 0:00）を過ぎていたら、resume ですぐ呼ぶ', () {
    fakeAsync((async) {
      var calls = 0;
      RefreshScheduler(onRefresh: () => calls++)
        ..schedule(now: _now)
        ..pause()
        ..resume(now: _nextDay.add(const Duration(hours: 1)));

      async.elapse(Duration.zero);
      expect(calls, 1);
    });
  });

  test('schedule を呼ぶ前や cancel のあとの resume では、何も仕掛けない', () {
    fakeAsync((async) {
      final scheduler = RefreshScheduler(onRefresh: () {})..resume(now: _now);
      expect(async.pendingTimers, isEmpty);

      scheduler
        ..schedule(now: _now)
        ..cancel()
        ..resume(now: _now);
      expect(async.pendingTimers, isEmpty);
    });
  });
}
