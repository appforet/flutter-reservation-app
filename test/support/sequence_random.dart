import 'dart:math';

/// 決まった順に値を返す乱数。
class SequenceRandom implements Random {
  SequenceRandom(this._values);

  final List<int> _values;
  int _index = 0;

  @override
  int nextInt(int max) {
    final value = _values[_index++ % _values.length];
    if (value >= max) throw ArgumentError('$value は $max 未満にする');
    return value;
  }

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
}
