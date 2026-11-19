import 'dart:async';

import 'package:reservation_app/features/auth/domain/member_repository.dart';
import 'package:reservation_app/features/auth/domain/user_role.dart';

/// 手書きの偽物のメンバー。uid ごとの役割を Stream で流し直せる。
class FakeMemberRepository implements MemberRepository {
  FakeMemberRepository({Set<String> staffUids = const {'demo-staff'}})
    : _staffUids = {...staffUids};

  final Set<String> _staffUids;
  final _controllers = <String, StreamController<UserRole>>{};

  /// `true` の間は役割を流さない（読み込み中のまま）。
  bool holdRoles = false;

  /// 購読した uid の記録。
  final watchedUids = <String>[];

  @override
  Stream<UserRole> watchRole({required String storeId, required String uid}) {
    watchedUids.add(uid);
    final controller = _controllers[uid] = StreamController<UserRole>();
    if (!holdRoles) controller.add(_roleOf(uid));
    return controller.stream;
  }

  UserRole _roleOf(String uid) =>
      _staffUids.contains(uid) ? UserRole.staff : UserRole.customer;

  /// 止めていた役割を流す。
  void releaseRoles() {
    holdRoles = false;
    for (final MapEntry(:key, :value) in _controllers.entries) {
      value.add(_roleOf(key));
    }
  }

  /// [uid] の購読にエラーを流す。
  void emitError(String uid, Object error) =>
      _controllers[uid]!.addError(error);
}
