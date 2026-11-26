import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'signed_out_landing.g.dart';

/// ログインしていない人が、ログインしていない人の画面のほかを開いたときの移り先
/// （ログアウトしたあとの移り先）。ふつうはようこそ（#87 要件 15）。
///
/// 書き込みで認証の失効が分かり、ログインの有効期限切れのダイアログ（D-11）の
/// 「ログイン画面へ」でログアウトしたときだけ、ボタンの名前のとおりログイン画面に
/// 移す（#87 要件 36）。次にログインしたら、ようこそに戻す（ルーターが [reset] を呼ぶ）。
@Riverpod(keepAlive: true)
class SignedOutLanding extends _$SignedOutLanding {
  @override
  String build() => AppRoutes.welcome;

  /// 次のログアウトのあとは、ログイン画面に移す。
  void landOnLogin() => state = AppRoutes.login;

  /// ようこそに戻す。
  void reset() => state = AppRoutes.welcome;
}
