import 'dart:async';

import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/features/auth/data/auth_repository.dart';
import 'package:reservation_app/features/profile/data/profile_repository.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'profile_service.g.dart';

/// プロフィールの保存（#134 要件 6・39）。
///
/// プロフィール（`profile` のリポジトリ）を書いたあと、ログインのアカウント（`auth` の
/// リポジトリ）の表示名にもお名前を書くので、2 つのリポジトリを組み合わせるサービスにする。
class ProfileService {
  ProfileService(this.ref);

  final Ref ref;

  /// [uid] のプロフィールを [fields] で保存する。失敗は `WriteException` で投げる。
  ///
  /// 保存できたら、表示名にもお名前を書く（#134 要件 6）。お名前はプロフィールから
  /// 出すので、表示名の書き込みは待たず、失敗しても保存は成功のままにする（リポジトリが
  /// 失敗を記録する）。
  Future<void> saveProfile({
    required String uid,
    required ProfileFields fields,
  }) async {
    // 書き込みの間に画面が閉じても続けられるよう、先に取り出しておく。
    final auth = ref.read(authRepositoryProvider);
    await ref
        .read(profileRepositoryProvider)
        .updateProfile(
          storeId: ref.read(storeIdProvider),
          uid: uid,
          fields: fields,
        );
    unawaited(auth.updateDisplayName(uid: uid, name: fields.fullName));
  }
}

/// プロフィールのサービス。
@Riverpod(keepAlive: true)
ProfileService profileService(Ref ref) => ProfileService(ref);
