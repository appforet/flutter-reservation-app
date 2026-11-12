import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'clock.g.dart';

/// 現在時刻の取得元。アプリのコードは `DateTime.now()` を直接呼ばず、これを使う。
// 実装を差し替えるためのインターフェースなので、メソッドは 1 つでよい。
// ignore: one_member_abstracts
abstract interface class Clock {
  DateTime now();
}

/// 端末の時計から現在時刻を返す。
class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

/// 時計。テストでは固定の時刻を返す実装に差し替える。
@Riverpod(keepAlive: true)
Clock clock(Ref ref) => const SystemClock();
