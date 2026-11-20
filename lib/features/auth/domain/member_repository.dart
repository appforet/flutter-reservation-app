import 'package:reservation_app/features/auth/domain/user_role.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'member_repository.g.dart';

/// メンバー（`stores/{storeId}/members/{uid}`）。アカウントの役割を知るために使う。
// 実装を差し替えるためのインターフェースなので、メソッドは 1 つでよい。
// ignore: one_member_abstracts
abstract interface class MemberRepository {
  /// [uid] の役割を購読する。ドキュメントがあり `role` が `staff` ならスタッフ、
  /// なければお客さん。失敗は `AuthException` の各クラスで流す。
  Stream<UserRole> watchRole({required String storeId, required String uid});
}

/// メンバーのリポジトリ。`app_container.dart` で Firestore の実装に、テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
MemberRepository memberRepository(Ref ref) =>
    throw UnimplementedError('app_container.dart またはテストで差し替える');
