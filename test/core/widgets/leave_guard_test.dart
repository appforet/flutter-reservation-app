import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/widgets/leave_guard.dart';

/// [registry] の下に、[guards] の数だけ確かめる処理を重ねて置く（外側が下の画面）。
Widget _nested(LeaveGuardRegistry registry, List<LeaveCheck> guards) {
  Widget child = const SizedBox();
  for (final check in guards.reversed) {
    child = LeaveGuard(check: check, child: child);
  }
  return Directionality(
    textDirection: TextDirection.ltr,
    child: LeaveGuardScope(registry: registry, child: child),
  );
}

void main() {
  Future<bool> stay() async => false;
  Future<bool> leave() async => true;

  testWidgets('確かめる処理がなければ null（そのまま離れてよい）', (tester) async {
    final registry = LeaveGuardRegistry();
    await tester.pumpWidget(_nested(registry, []));

    expect(registry.check, isNull);
  });

  testWidgets('置いた画面がある間は、その処理を呼ぶ。画面がなくなったら外す', (tester) async {
    final registry = LeaveGuardRegistry();
    await tester.pumpWidget(_nested(registry, [stay]));
    expect(await registry.check!(), isFalse);

    await tester.pumpWidget(_nested(registry, []));
    expect(registry.check, isNull);
  });

  testWidgets('重なったときは上の画面のものを使い、上の画面が閉じたら下の画面のものに戻る', (
    tester,
  ) async {
    final registry = LeaveGuardRegistry();
    await tester.pumpWidget(_nested(registry, [stay, leave]));
    expect(await registry.check!(), isTrue, reason: '上の画面のもの');

    await tester.pumpWidget(_nested(registry, [stay]));
    expect(registry.check, isNotNull, reason: '下の画面のものは外さない');
    expect(await registry.check!(), isFalse);
  });

  testWidgets('作り直された画面の新しい処理を呼ぶ', (tester) async {
    final registry = LeaveGuardRegistry();
    await tester.pumpWidget(_nested(registry, [stay]));
    await tester.pumpWidget(_nested(registry, [leave]));

    expect(await registry.check!(), isTrue);
  });
}
