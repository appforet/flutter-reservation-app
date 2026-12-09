import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'signup_attempt.g.dart';

/// アカウント登録の処理中か（#223）。
///
/// アカウント登録の画面の ViewModel（画面ごとに作り直される）ではなく、ここで持つ。
/// 処理中に戻って登録の画面を開き直しても処理中のままにし、前の登録が終わるまで、
/// もう一度登録できないようにするため。
///
/// ログインの `LoginAttempt` とは分ける。登録の処理中に戻っても、ようこそ・ログインの
/// ボタンは今までどおり押せるようにするため。
///
/// 寿命は、読んでいる ViewModel がある間と、登録の処理中（自動で破棄）。
@riverpod
class SignupAttempt extends _$SignupAttempt {
  @override
  bool build() => false;

  /// 処理中でなければ、処理中にして [operation] を行い、その結果を返す。処理中なら、
  /// 何もせず `null` を返す。
  ///
  /// 処理中は、読んでいる画面が閉じても破棄しない。終わったら、成功・失敗・想定外の
  /// エラーのどれでも、処理中を戻す。
  Future<T?> run<T extends Object>(Future<T> Function() operation) async {
    if (state) return null;
    state = true;
    final keepAlive = ref.keepAlive();
    try {
      return await operation();
    } finally {
      if (ref.mounted) state = false;
      keepAlive.close();
    }
  }
}
