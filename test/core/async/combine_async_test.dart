import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/async/combine_async.dart';
import 'package:reservation_app/core/async/no_retry.dart';

/// 一度読み終えた（[fail] なら失敗した）あと、読み直している間の値。
Future<AsyncValue<int>> _reloading({required bool fail}) async {
  final container = ProviderContainer.test();
  var calls = 0;
  final provider = FutureProvider<int>((ref) async {
    calls++;
    if (fail && calls == 1) throw Exception('offline');
    return 1;
  }, retry: noRetry);
  container.listen(provider, (_, _) {});
  await container.read(provider.future).then((_) {}, onError: (_) {});
  container.invalidate(provider);
  return container.read(provider);
}

void main() {
  group('いくつかの読み込みを 1 つの部分としてまとめる', () {
    const one = AsyncData<int>(1);
    const two = AsyncData<String>('2');
    final failed = AsyncError<int>(Exception('offline'), StackTrace.empty);

    test('すべて値がそろったら、組み合わせた値になる', () {
      expect(
        combineAsync([one, two], () => 'done'),
        const AsyncData('done'),
      );
    });

    test('どれかが読み込み中なら、読み込み中になる（組み合わせない）', () {
      var combined = false;
      final value = combineAsync([
        one,
        const AsyncLoading<String>(),
      ], () => combined = true);

      expect(value, isA<AsyncLoading<bool>>());
      expect(combined, isFalse);
    });

    test('どれかが失敗したら、ほかが読み込み中でも失敗になる', () {
      final value = combineAsync([
        const AsyncLoading<String>(),
        failed,
      ], () => 'done');

      expect(value, isA<AsyncError<String>>());
      expect(value.error, failed.error);
    });

    test('再試行で読み直している間（失敗のあとの読み込み中）は、読み込み中になる', () async {
      final retrying = await _reloading(fail: true);
      expect(retrying.hasError, isTrue);
      expect(retrying.isLoading, isTrue);

      expect(
        combineAsync([one, retrying], () => 'done'),
        isA<AsyncLoading<String>>(),
      );
    });

    test('値のあとに読み直している間も、前の値を組み合わせず読み込み中になる', () async {
      final reloading = await _reloading(fail: false);
      expect(reloading.hasValue, isTrue);

      expect(
        combineAsync([reloading, two], () => 'done'),
        isA<AsyncLoading<String>>(),
      );
    });
  });
}
