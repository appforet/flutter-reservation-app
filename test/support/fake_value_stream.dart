import 'dart:async';

/// 偽物のリポジトリの購読に使う、値を流し直せる Stream の元。
///
/// 購読されると今の値（または [error]）をすぐに流し、[emit] で全員に新しい値を流す。
/// リアルタイムの更新（要件 26）の再現に使う。
class FakeValueStream<T> {
  FakeValueStream(this._value);

  T _value;
  final _listeners = <StreamController<T>>[];

  /// 次からの購読で、値の代わりに流すエラー。
  Object? error;

  /// `true` の間は、購読されても何も流さない（読み込み中のまま）。
  bool hold = false;

  /// 購読された回数（読み直したかを確かめるために使う）。
  int listenCount = 0;

  T get value => _value;

  Stream<T> stream() {
    listenCount++;
    late final StreamController<T> controller;
    controller = StreamController<T>(
      onCancel: () => _listeners.remove(controller),
    );
    _listeners.add(controller);
    if (!hold) _deliver(controller);
    return controller.stream;
  }

  /// 新しい値を、いま購読している全員に流す。
  void emit(T value) {
    _value = value;
    for (final controller in [..._listeners]) {
      controller.add(value);
    }
  }

  /// エラーを、いま購読している全員に流す（値を流したあとに購読が失敗したときの
  /// 再現。次からの購読には流さない）。
  void emitError(Object error) {
    for (final controller in [..._listeners]) {
      controller.addError(error);
    }
  }

  /// [hold] で止めていた値を流す。
  void release() {
    hold = false;
    [..._listeners].forEach(_deliver);
  }

  void _deliver(StreamController<T> controller) {
    final error = this.error;
    if (error != null) {
      controller.addError(error);
    } else {
      controller.add(_value);
    }
  }
}
