import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/routing/signed_out_landing.dart';
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'auth_service.g.dart';

/// ほかの機能の画面から使う、認証の処理。
///
/// 書き込みで認証の失効が分かったときのログアウトは、7 つの画面（予約の確定・
/// お客さんの予約一覧・スタッフの予約一覧・メニューの編集・営業時間・休業日・
/// プロフィール編集）が
/// 同じように行うので、ここにまとめる。各画面の ViewModel が、認証の失効のあとの
/// ログアウトの操作から [signOutAfterSessionExpired] を呼び、画面がその操作を
/// `WriteFailureHandler` に渡す（#202 要件 13）。ログアウトは、
/// ログインの有効期限切れのダイアログ（D-11）を閉じてから行う（#87 要件 36）。
///
/// リポジトリを 1 回呼ぶだけだが、7 つの画面に同じ処理を書かずに済むようにするため、
/// サービスにしている（技術的な決定 25 は、リポジトリを直接呼ぶことを許すだけで、
/// 求めてはいない）。ログイン中のアカウントを読むだけの処理（例: 予約の確定の
/// サービスの `currentUser`）は、今までどおりリポジトリから直接読む。
///
/// 「ログアウト」の操作（マイページ・管理者のホーム・役割の読み込みに失敗した画面）の
/// 処理も、ここに置く（#202 要件 9）。確認のダイアログ（`LogoutDialog`）は、呼ぶ側が
/// 出し、本文に使う匿名かどうかは [isAnonymousOrUnknown] で得る。
class AuthService {
  AuthService(this.ref);

  final Ref ref;

  /// 書き込みで認証の失効が分かったあとに、ログアウトする（要件 63、技術的な決定 52）。
  ///
  /// D-11 のボタンの「ログイン画面へ」のとおり、ログアウトのあとはようこそではなく
  /// ログイン画面に移す（#87 要件 36。移動は行き先の振り分けに任せる）。
  /// 失敗はそのまま投げる（移り先は、ようこそに戻しておく）。
  Future<void> signOutAfterSessionExpired() async {
    final landing = ref.read(signedOutLandingProvider.notifier)..landOnLogin();
    try {
      await ref.read(authRepositoryProvider).signOut();
    } on Object {
      landing.reset();
      rethrow;
    }
  }

  /// ログアウトの確認の本文を、匿名のアカウント向けにするか。
  ///
  /// 匿名アカウントは、ログアウトすると二度とログインできない（要件 10）ので、本文で
  /// 知らせる。ログイン状態を戻している途中などで匿名かどうか分からないときも `true`。
  bool get isAnonymousOrUnknown =>
      ref.read(authRepositoryProvider).currentUser?.isAnonymous ?? true;

  /// ログアウトする（「ログアウト」の確認で「ログアウト」を選んだあと）。ログアウト
  /// したあとの画面の移動は、行き先の振り分けに任せる。
  ///
  /// 失敗は記録して、`false` を返す（投げない）。呼び出し元の画面がなくなっても
  /// 動く（このサービスは破棄されない）。
  Future<bool> logout() async {
    final logger = ref.read(appLoggerProvider);
    try {
      await ref.read(authRepositoryProvider).signOut();
    } on Object catch (error, stackTrace) {
      logger.error('ログアウトできませんでした', error: error, stackTrace: stackTrace);
      return false;
    }
    // ログイン状態の購読が失敗して終わっていると、ログアウトしたことが届かない。
    // 再試行と同じく読み直して、ログアウトの状態にする。
    if (ref.read(authUserProvider).hasError) {
      ref.invalidate(authUserProvider);
    }
    return true;
  }
}

/// 認証のサービス。
@Riverpod(keepAlive: true)
AuthService authService(Ref ref) => AuthService(ref);
