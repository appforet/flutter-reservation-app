import 'package:reservation_app/core/routing/signed_out_landing.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'auth_service.g.dart';

/// ほかの機能の画面から使う、認証の処理。
///
/// 書き込みで認証の失効が分かったときのログアウトは、7 つの画面（予約の確定・
/// お客さんの予約一覧・スタッフの予約一覧・メニューの編集・営業時間・休業日・
/// プロフィール編集）が
/// 同じように行うので、ここにまとめる。各画面は `WriteFailureHandler`（または
/// `handleWriteFailure`）に [signOutAfterSessionExpired] を渡す。ログアウトは、
/// ログインの有効期限切れのダイアログ（D-11）を閉じてから行う（#87 要件 36）。
///
/// リポジトリを 1 回呼ぶだけだが、7 つの画面に同じ処理を書かずに済むようにするため、
/// サービスにしている（技術的な決定 25 は、リポジトリを直接呼ぶことを許すだけで、
/// 求めてはいない）。ログイン中のアカウントを読むだけの処理（例: 予約の確定の
/// サービスの `currentUser`）は、今までどおりリポジトリから直接読む。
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
}

/// 認証のサービス。
@Riverpod(keepAlive: true)
AuthService authService(Ref ref) => AuthService(ref);
