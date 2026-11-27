import 'dart:async';

import 'package:reservation_app/core/errors/write_exception.dart';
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

  /// [watchProfile] の最初の値を止めておくための仕掛け。完了させるまで流さない（読み込み中の再現）。
  Completer<void>? watchGate;

  /// [updateProfile] を呼んだ記録。
  final updateCalls = <({String uid, ProfileFields fields})>[];

  /// [updateProfile] を止めておくための仕掛け。完了させるまで終わらない。
  Completer<void>? updateGate;

  /// 次の [updateProfile] で投げるエラー（1 回だけ）。
  Exception? nextUpdateError;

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
    await watchGate?.future;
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

  @override
  Future<void> updateProfile({
    required String storeId,
    required String uid,
    required ProfileFields fields,
  }) async {
    updateCalls.add((uid: uid, fields: fields));
    await updateGate?.future;
    final error = nextUpdateError;
    if (error != null) {
      nextUpdateError = null;
      throw error;
    }
    final current = _profiles[uid];
    // 本物と同じく、ドキュメントがなければ書かずに通信の失敗にする。
    if (current == null) {
      throw const WriteNetworkException(ProfileNotFoundException());
    }
    final profile = current.copyWith(fields: fields);
    _profiles[uid] = profile;
    _controllers[uid]?.add(profile);
  }

  /// [uid] のプロフィールを、ほかの端末などで書き換えたこと（購読に新しい値が流れる）を再現する。
  void changeProfile(String uid, ProfileFields fields) {
    final profile = _profiles[uid]!.copyWith(fields: fields);
    _profiles[uid] = profile;
    _controllers[uid]?.add(profile);
  }

  /// [uid] のプロフィールを、購読に流さずに置く（再試行で読み直すと読める）。
  void putProfile(String uid, CustomerProfile profile) =>
      _profiles[uid] = profile;

  /// サーバーでプロフィールのドキュメントがなくなったこと（毎日のリセット）を再現する。
  void deleteProfile(String uid) {
    _profiles.remove(uid);
    _controllers[uid]?.addError(const ProfileNotFoundException());
  }
}
