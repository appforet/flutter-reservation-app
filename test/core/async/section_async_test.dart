import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/async/section_async.dart';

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
  final error = Exception('offline');
  final failed = AsyncError<int>(error, StackTrace.empty);

  group('画面の部分に出す値にする（sectionAsync）', () {
    String twice(int value) => '${value * 2}';

    test('値があれば、求めた値にする', () {
      expect(sectionAsync(const AsyncData(1), twice), const AsyncData('2'));
    });

    test('読み込み中は、読み込み中にする', () {
      expect(
        sectionAsync(const AsyncLoading<int>(), twice),
        isA<AsyncLoading<String>>(),
      );
    });

    test('失敗は、失敗にする', () {
      final value = sectionAsync(failed, twice);
      expect(value, isA<AsyncError<String>>());
      expect(value.error, error);
    });

    test('値のあとの読み直しの途中は、前の値で求めた値を出し続ける', () async {
      final reloading = await _reloading(fail: false);
      expect(reloading.isLoading, isTrue);

      expect(sectionAsync(reloading, twice), const AsyncData('2'));
    });

    test('失敗のあとの読み直しの途中は、読み込み中にする', () async {
      final reloading = await _reloading(fail: true);
      expect(reloading.isLoading, isTrue);
      expect(reloading.hasError, isTrue);

      expect(sectionAsync(reloading, twice), isA<AsyncLoading<String>>());
    });
  });

  group('部分の出し方の判定', () {
    test('値を出すのは、値があって失敗していないとき', () async {
      expect(sectionShowsData(const AsyncData(1)), isTrue);
      expect(sectionShowsData(await _reloading(fail: false)), isTrue);
      expect(sectionShowsData(const AsyncLoading<int>()), isFalse);
      expect(sectionShowsData(failed), isFalse);
      expect(sectionShowsData(await _reloading(fail: true)), isFalse);
    });

    test('失敗を出すのは、失敗していて読み直しの途中でないとき', () async {
      expect(sectionFailed(failed), isTrue);
      expect(sectionFailed(await _reloading(fail: true)), isFalse);
      expect(sectionFailed(const AsyncData(1)), isFalse);
      expect(sectionFailed(const AsyncLoading<int>()), isFalse);
    });
  });
}
