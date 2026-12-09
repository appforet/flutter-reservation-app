import 'package:flutter_riverpod/flutter_riverpod.dart';

// 読み込んだ値（AsyncValue）を、画面の 1 つの部分（`AsyncSection`）に出すときの決まり。
// 読み込み中・失敗の見え方（要件 57・58）を画面ごとにずらさないよう、ViewModel と
// `AsyncSection` は、ここの関数で判定する（#230）。
//
// - 失敗していて、読み直しの途中でないとき: 失敗
// - 値があって、失敗していないとき: 値（読み直しの途中でも、前の値を出し続ける）
// - それ以外（読み込み中、失敗のあとの読み直しの途中）: 読み込み中
//
// いくつかの値を 1 つの部分にまとめるときは、`combineAsync` を使う（読み直しの途中は、
// 値があっても読み込み中にする）。

/// [value] を、画面の部分に失敗として出すか（読み直しの途中は出さない）。
bool sectionFailed(AsyncValue<Object?> value) =>
    value.hasError && !value.isLoading;

/// [value] を、画面の部分に値として出すか。
bool sectionShowsData(AsyncValue<Object?> value) =>
    value.hasValue && !value.hasError;

/// [value] を、画面の部分に出す値にする。失敗は失敗、値を出すときは [data] で求めた値、
/// それ以外は読み込み中にする。
AsyncValue<R> sectionAsync<T, R>(
  AsyncValue<T> value,
  R Function(T value) data,
) {
  if (sectionFailed(value)) {
    return AsyncError(value.error!, value.stackTrace ?? StackTrace.empty);
  }
  if (sectionShowsData(value)) return AsyncData(data(value.requireValue));
  return AsyncLoading<R>();
}
