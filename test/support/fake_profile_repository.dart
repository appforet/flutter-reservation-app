import 'dart:async';

import 'package:reservation_app/features/profile/data/profile_repository.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';

/// 手書きの偽物のプロフィール。uid ごとのプロフィールと、次の会員番号をメモリに持つ。
class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository({Map<String, CustomerProfile> profiles = const {}})
    : _profiles = {...profiles};

  final Map<String, CustomerProfile> _profiles;
  final _controllers = <String, StreamController<CustomerProfile>>{};

  /// 次に付ける会員番号。
  int nextMemberNumber = 1;

  /// [createProfileIfAbsent] を呼んだ記録（作ったかどうかによらない）。
  final createCalls = <({String uid, ProfileFields fields})>[];

  /// 作った（書き込んだ）記録。
  final created = <String>[];

  /// [createProfileIfAbsent] を止めておくための仕掛け。完了させるまで終わらない。
  Completer<void>? createGate;

  /// 次の [createProfileIfAbsent] で投げるエラー（1 回だけ）。
  Exception? nextCreateError;

  /// `true` の間は、[createProfileIfAbsent] が終わらない（15 秒の時間切れの再現）。
  bool hangCreates = false;

  /// [uid] の今のプロフィール。
  CustomerProfile? profileOf(String uid) => _profiles[uid];

  @override
  Stream<CustomerProfile> watchProfile({
    required String storeId,
    required String uid,
  }) {
    final controller = _controllers[uid] ??=
        StreamController<CustomerProfile>.broadcast();
    return _watch(uid, controller);
  }

  Stream<CustomerProfile> _watch(
    String uid,
    StreamController<CustomerProfile> controller,
  ) async* {
    final profile = _profiles[uid];
    if (profile == null) {
      // エラーを流しても、購読は続ける（本物と同じ）。
      yield* Stream<CustomerProfile>.error(const ProfileNotFoundException());
    } else {
      yield profile;
    }
    yield* controller.stream;
  }

  @override
  Future<bool> createProfileIfAbsent({
    required String storeId,
    required String uid,
    required ProfileFields fields,
  }) async {
    createCalls.add((uid: uid, fields: fields));
    await createGate?.future;
    if (hangCreates) await Completer<void>().future;
    final error = nextCreateError;
    if (error != null) {
      nextCreateError = null;
      throw error;
    }
    if (_profiles.containsKey(uid)) return false;
    final profile = CustomerProfile(
      memberNumber: nextMemberNumber++,
      fields: fields,
    );
    _profiles[uid] = profile;
    created.add(uid);
    _controllers[uid]?.add(profile);
    return true;
  }

  /// サーバーでプロフィールのドキュメントがなくなったこと（毎日のリセット）を再現する。
  void deleteProfile(String uid) {
    _profiles.remove(uid);
    _controllers[uid]?.addError(const ProfileNotFoundException());
  }
}
