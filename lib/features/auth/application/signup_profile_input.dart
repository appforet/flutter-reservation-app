import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'signup_profile_input.g.dart';

/// アカウント登録の画面で入れたプロフィールの項目と、その登録で作ったアカウントの uid。
typedef SignupProfile = ({String uid, ProfileFields fields});

/// アカウント登録の画面で入れたプロフィールの項目を、プロフィールを作るところ
/// （`customerProfileSetup`）へ渡すための一時的な値（#134 要件 27・29、技術的な決定 6）。
///
/// アプリを閉じるまで覚えておき、セッションの失敗の画面の再試行でも使う。使うのは、
/// ログインしたアカウントの uid が `SignupProfile.uid` と同じときだけ。次のときに捨てる。
///
/// - 登録が失敗したとき（[discardAll]）。
/// - プロフィールを作り終わったとき（[discard]）。
/// - ログアウトしたとき・別のアカウントに切り替わったとき（ログイン状態の変化を見て捨てる）。
@Riverpod(keepAlive: true)
class SignupProfileInput extends _$SignupProfileInput {
  @override
  SignupProfile? build() {
    // ログインしていたアカウントが変わった（ログアウト・別のアカウントでログイン）ときに
    // 捨てる。覚えた時点のログイン状態とは比べない（アカウントを作った直後は、まだ
    // 前の「ログインしていない」が残っていることがあり、覚えてすぐに捨ててしまう）。
    ref.listen<AsyncValue<AuthUser?>>(authUserProvider, (previous, next) {
      final before = previous?.value?.uid;
      if (before == null || next is! AsyncData) return;
      if (next.value?.uid != before && state?.uid == before) state = null;
    });
    return null;
  }

  /// 登録で作ったアカウント [uid] と、入れた項目 [fields] を覚える。
  void remember({required String uid, required ProfileFields fields}) =>
      state = (uid: uid, fields: fields);

  /// [uid] のアカウントの登録で入れた項目。ほかのアカウントの入力しかない・入力が
  /// ないときは `null`。
  ProfileFields? fieldsFor(String uid) {
    final input = state;
    return input != null && input.uid == uid ? input.fields : null;
  }

  /// [uid] のアカウントの入力なら捨てる（プロフィールを作り終わったとき）。
  void discard(String uid) {
    if (state?.uid == uid) state = null;
  }

  /// 覚えている入力を捨てる（登録を始めるとき・登録が失敗したとき）。
  void discardAll() => state = null;
}
