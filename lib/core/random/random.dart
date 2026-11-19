import 'dart:math';

import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'random.g.dart';

/// 乱数。アプリのコードは `Random()` を直接作らず、これを使う。
/// テストでは決まった値を返す実装に差し替える。
@Riverpod(keepAlive: true)
Random random(Ref ref) => Random.secure();
