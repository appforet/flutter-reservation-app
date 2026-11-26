import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'auth_service.g.dart';

/// ほかの機能の画面から使う、認証の処理。
///
/// 書き込みで認証の失効が分かったときのログアウトは、6 つの画面（予約の確定・
/// お客さんの予約一覧・スタッフの予約一覧・メニューの編集・営業時間・休業日）が
/// 同じように行うので、ここにまとめる。各画面は `WriteFailureHandler`（または
/// `handleWriteFailure`）に [signOutAfterSessionExpired] を渡す。ログアウトは、
/// ログインの有効期限切れのダイアログ（D-11）を閉じてから行う（#87 要件 36）。
///
/// リポジトリを 1 回呼ぶだけだが、6 つの画面に同じ処理を書かずに済むようにするため、
/// サービスにしている（技術的な決定 25 は、リポジトリを直接呼ぶことを許すだけで、
/// 求めてはいない）。ログイン中のアカウントを読むだけの処理（例: 予約の確定の
/// サービスの `currentUser`）は、今までどおりリポジトリから直接読む。
class AuthService {
  AuthService(this.ref);

  final Ref ref;

  /// 書き込みで認証の失効が分かったあとに、ログアウトする（要件 63、技術的な決定 52）。
  ///
  /// ログイン画面への移動は、行き先の振り分けに任せる。失敗はそのまま投げる。
  Future<void> signOutAfterSessionExpired() =>
      ref.read(authRepositoryProvider).signOut();
}

/// 認証のサービス。
@Riverpod(keepAlive: true)
AuthService authService(Ref ref) => AuthService(ref);
