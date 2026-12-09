// E2E テスト（integration_test/）で共通に使う、待ち方と押し方。
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/reservation/domain/slot_minutes.dart';
import 'package:reservation_app/features/reservation/presentation/week_table.dart';

/// エミュレータとのやり取りを待つ上限。
const e2eTimeout = Duration(seconds: 30);

/// [dates] の日の、週の表の ◎ のます目のうち、最初のもの（日付の早い順、時刻の早い順）。
///
/// ます目は `WeekTableKeys.cell` で探す（Key の文字列の形には頼らない）。
(JstDate, JstTime) firstFreeCell(Iterable<JstDate> dates) {
  for (final date in dates) {
    for (var minutes = 0; minutes < 24 * 60; minutes += slotMinutes) {
      final time = JstTime.fromMinutes(minutes);
      final mark = find.descendant(
        of: find.byKey(WeekTableKeys.cell(date, time)),
        matching: find.text('◎'),
      );
      if (mark.evaluate().isNotEmpty) return (date, time);
    }
  }
  fail('週の表に、予約できる時間（◎）がありません: $dates');
}

/// [finder] が見つかるまで、画面を更新しながら待つ。
///
/// エミュレータとの通信中は進行表示が回り続けるので、`pumpAndSettle` では待てない。
Future<void> pumpUntilFound(WidgetTester tester, Finder finder) async {
  final deadline = DateTime.now().add(e2eTimeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(deadline)) {
      fail('$e2eTimeout 待っても見つかりませんでした: $finder');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// [finder] が見つかるまで待ってから押し、画面の切り替えの動きが終わるまで進める。
Future<void> tapWhenFound(WidgetTester tester, Finder finder) async {
  await pumpUntilFound(tester, finder);
  await tester.ensureVisible(finder.first);
  await tester.tap(finder.first);
  await tester.pump();
  // 画面の切り替えの動き（300ms ほど）を進める。
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
