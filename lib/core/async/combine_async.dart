import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/async/section_async.dart';

/// いくつかの読み込み（[values]）を、画面の 1 つの部分として 1 つにまとめる。
///
/// - どれかが失敗したら（再試行で読み直している間を除く）、失敗にする。
/// - どれかが読み込み中・値なしなら、読み込み中にする。読み直している間
///   （再試行や、元の値が替わって読み直すとき）は、前の値を組み合わせない。
///   Stream から次の値が届いただけ（リアルタイムの更新）のときは、
///   読み込み中にはならない。
/// - すべての値がそろったら、[combine] で組み合わせた値にする。
///
/// 読み込み中・失敗の見え方（要件 57・58）を画面ごとにずらさないよう、
/// いくつかの値をまとめる provider は、これを使う。
AsyncValue<R> combineAsync<R>(
  List<AsyncValue<Object?>> values,
  R Function() combine,
) {
  for (final value in values) {
    // 再試行で読み直している間は、失敗ではなく読み込み中として扱う。
    if (sectionFailed(value)) {
      return AsyncError(value.error!, value.stackTrace ?? StackTrace.empty);
    }
  }
  if (values.any((value) => value.isLoading || !value.hasValue)) {
    return AsyncLoading<R>();
  }
  return AsyncData(combine());
}
