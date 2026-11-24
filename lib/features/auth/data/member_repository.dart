import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/features/auth/data/firebase_error_mapping.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/user_role.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'member_repository.g.dart';

/// 役割の判定に使う、メンバーのドキュメントの読み込み結果。
typedef MemberSnapshot = ({bool isFromCache, Map<String, Object?>? data});

/// 最初の役割をサーバーから読むまでの待ち時間（技術的な決定 52 の 15 秒）。
const memberFirstReadTimeout = Duration(seconds: 15);

/// メンバー（`stores/{storeId}/members/{uid}`。Firestore）。アカウントの役割を知るために使う。
class MemberRepository {
  MemberRepository({required FirebaseFirestore firestore})
    : _firestore = firestore;

  final FirebaseFirestore _firestore;

  /// [uid] の役割を購読する。ドキュメントがあり `role` が `staff` ならスタッフ、
  /// なければお客さん。失敗は `AuthException` の各クラスで流す。
  Stream<UserRole> watchRole({required String storeId, required String uid}) =>
      roleFromMemberSnapshots(
        _firestore
            .doc('stores/$storeId/members/$uid')
            // キャッシュの結果のあとに、サーバーで確かめた結果も必ず受け取るため、
            // 中身が同じでも読み込み元の変化を受け取る。
            .snapshots(includeMetadataChanges: true)
            .map(
              (snapshot) => (
                isFromCache: snapshot.metadata.isFromCache,
                data: snapshot.data(),
              ),
            ),
        firstReadTimeout: memberFirstReadTimeout,
      );
}

/// メンバーのリポジトリ。テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
MemberRepository memberRepository(Ref ref) =>
    MemberRepository(firestore: FirebaseFirestore.instance);

/// メンバーのドキュメントの読み込み結果から、役割を求める。
///
/// - ドキュメントがあり `role` が `staff` ならスタッフ、それ以外はお客さん。
/// - 端末のキャッシュから流れた結果は使わない。オフラインでは、Firestore は
///   「ドキュメントなし」をキャッシュから流すため、スタッフをお客さんと
///   決めてしまう（技術的な決定 28: 役割が分かるまで行き先を決めない）。
/// - 最初の役割を [firstReadTimeout] の間にサーバーから読めなければ、通信の失敗にする。
/// - 失敗は `AuthException` の各クラスに変える。
Stream<UserRole> roleFromMemberSnapshots(
  Stream<MemberSnapshot> snapshots, {
  required Duration firstReadTimeout,
}) {
  final roles = snapshots
      .where((snapshot) => !snapshot.isFromCache)
      .map(
        (snapshot) => snapshot.data?['role'] == 'staff'
            ? UserRole.staff
            : UserRole.customer,
      )
      .distinct()
      .handleError((Object error) => throw mapFirestoreReadError(error));
  return _failIfFirstEventIsLate(roles, firstReadTimeout);
}

/// [source] の最初の値が [limit] の間に届かなければ、通信の失敗を流して終える。
/// 2 つ目以降の値の間隔には制限をかけない。
Stream<T> _failIfFirstEventIsLate<T>(Stream<T> source, Duration limit) {
  late final StreamController<T> controller;
  StreamSubscription<T>? subscription;
  Timer? timer;
  controller = StreamController<T>(
    onListen: () {
      timer = Timer(limit, () {
        controller.addError(
          AuthNetworkException(TimeoutException('役割を読めませんでした', limit)),
        );
        unawaited(subscription?.cancel());
        unawaited(controller.close());
      });
      subscription = source.listen(
        (value) {
          timer?.cancel();
          controller.add(value);
        },
        onError: (Object error, StackTrace stackTrace) {
          timer?.cancel();
          controller.addError(error, stackTrace);
        },
        onDone: () {
          timer?.cancel();
          unawaited(controller.close());
        },
      );
    },
    onPause: () => subscription?.pause(),
    onResume: () => subscription?.resume(),
    onCancel: () {
      timer?.cancel();
      return subscription?.cancel();
    },
  );
  return controller.stream;
}
