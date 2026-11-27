import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/core/async/no_retry.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'profile_repository.g.dart';

/// プロフィールの購読に使う、ドキュメントの読み込み結果。
typedef ProfileSnapshot = ({bool isFromCache, Map<String, Object?>? data});

/// 作ったあとのプロフィールのドキュメントが、サーバーでなくなっていた（要件 31）。
///
/// 毎日のリセットで消えたときなど。読み込みの失敗として扱い、作り直さない。
class ProfileNotFoundException implements Exception {
  const ProfileNotFoundException();

  @override
  String toString() => 'ProfileNotFoundException: プロフィールのドキュメントがありません';
}

/// お客さんのプロフィール（`stores/{storeId}/customers/{uid}`）と、次の会員番号
/// （`stores/{storeId}/counters/memberNumber`）。Firestore。
class ProfileRepository {
  ProfileRepository({required FirebaseFirestore firestore})
    : _firestore = firestore;

  final FirebaseFirestore _firestore;

  /// [uid] のプロフィールを購読する（要件 31）。
  ///
  /// サーバーでドキュメントがないと分かったときは [ProfileNotFoundException] を流す
  /// （購読は続ける）。キャッシュから流れた「ドキュメントなし」は使わない。
  Stream<CustomerProfile> watchProfile({
    required String storeId,
    required String uid,
  }) => profileFromSnapshots(
    _firestore
        .doc(_customerPath(storeId, uid))
        // キャッシュの「ドキュメントなし」のあとに、サーバーの結果も受け取るため。
        .snapshots(includeMetadataChanges: true)
        .map(
          (snapshot) => (
            isFromCache: snapshot.metadata.isFromCache,
            data: snapshot.data(),
          ),
        ),
  );

  /// [uid] のプロフィールがなければ、[fields] と次の会員番号で作る（要件 7・8・27）。
  ///
  /// 次の会員番号（`counters/memberNumber`）とプロフィールを、1 回のトランザクションの
  /// 中で読む（トランザクションの読み込みはサーバーから読むので、キャッシュの
  /// 「ドキュメントなし」で作らない。技術的な決定 5）。プロフィールがすでにあれば
  /// 何も書かずに `false` を返す。なければ next の番号で作って next を 1 つ進め、
  /// `true` を返す。失敗はそのまま投げる。
  Future<bool> createProfileIfAbsent({
    required String storeId,
    required String uid,
    required ProfileFields fields,
  }) {
    final customerRef = _firestore.doc(_customerPath(storeId, uid));
    final counterRef = _firestore.doc('stores/$storeId/counters/memberNumber');
    return _firestore.runTransaction((transaction) async {
      // 互いに関係しないので、同時に読む。
      final [customer, counter] = await Future.wait([
        transaction.get(customerRef),
        transaction.get(counterRef),
      ]);
      if (customer.exists) return false;
      final memberNumber = memberNumberToAssign(counter.data());
      transaction
        ..set(
          customerRef,
          newCustomerToFirestore(fields, memberNumber: memberNumber),
        )
        ..set(counterRef, {'next': memberNumber + 1});
      return true;
    });
  }

  /// [uid] のプロフィールの項目を [fields] に書き換える（#134 要件 39）。
  ///
  /// 会員番号と作った時刻は書かない（ルールは変えることを許さない）。保存した時刻は
  /// サーバーの時刻にする。ほかの書き込みと同じくトランザクションで書く（オフラインの
  /// ときは、端末にだけ書いて成功に見せず、失敗にする）。失敗は [WriteException] に
  /// 変えて投げる。
  ///
  /// ドキュメントがないとき（毎日のリセットで消えたなど）は、書かずに通信の失敗
  /// （[WriteNetworkException]）にする。ないドキュメントへの `update` はルールに
  /// `permission-denied` で拒まれ、認証の失効（D-11 とログアウト）として扱われてしまう
  /// ので、トランザクションの中で先に読んで確かめる（PR #141 のレビュー。拒まれ方は
  /// ルールのテストで確かめている）。
  Future<void> updateProfile({
    required String storeId,
    required String uid,
    required ProfileFields fields,
  }) {
    final ref = _firestore.doc(_customerPath(storeId, uid));
    return runFirestoreWrite(
      () => _firestore.runTransaction<void>((transaction) async {
        final current = await transaction.get(ref);
        if (!current.exists) {
          throw const WriteNetworkException(ProfileNotFoundException());
        }
        transaction.update(ref, customerUpdateToFirestore(fields));
      }, timeout: firestoreWriteTimeout),
    );
  }

  static String _customerPath(String storeId, String uid) =>
      'stores/$storeId/customers/$uid';
}

/// プロフィールのリポジトリ。テストでは偽物に差し替える。
@Riverpod(keepAlive: true)
ProfileRepository profileRepository(Ref ref) =>
    ProfileRepository(firestore: FirebaseFirestore.instance);

/// [uid] のお客さんのプロフィール（要件 31）。失敗しても自動では読み直さない。
@Riverpod(retry: noRetry)
Stream<CustomerProfile> customerProfile(Ref ref, String uid) => ref
    .watch(profileRepositoryProvider)
    .watchProfile(storeId: ref.watch(storeIdProvider), uid: uid);

/// プロフィールのドキュメントの読み込み結果を、プロフィールにする（要件 31）。
///
/// - ドキュメントがあれば、キャッシュの結果もサーバーの結果も流す。
/// - キャッシュから流れた「ドキュメントなし」は使わない（オフラインのときに、
///   消えたように見せない）。
/// - サーバーでドキュメントがないと分かったら、[ProfileNotFoundException] を流す。
///   購読は続けるので、ドキュメントができれば、また流す。
Stream<CustomerProfile> profileFromSnapshots(
  Stream<ProfileSnapshot> snapshots,
) => snapshots
    .where((snapshot) => snapshot.data != null || !snapshot.isFromCache)
    .map((
      snapshot,
    ) {
      final data = snapshot.data;
      if (data == null) throw const ProfileNotFoundException();
      return customerProfileFromFirestore(data);
    });

/// プロフィールのドキュメントを読む。項目がない・型が違うときは [FormatException] を投げる。
CustomerProfile customerProfileFromFirestore(Map<String, Object?> data) {
  T field<T>(String name) => switch (data[name]) {
    final T value => value,
    final value => throw FormatException('プロフィールの $name が読めません', value),
  };
  final birthDate = field<String?>('birthDate');
  return CustomerProfile(
    memberNumber: field<int>('memberNumber'),
    fields: ProfileFields(
      lastName: field<String>('lastName'),
      firstName: field<String>('firstName'),
      lastNameKana: field<String>('lastNameKana'),
      firstNameKana: field<String>('firstNameKana'),
      phoneNumber: field<String>('phoneNumber'),
      birthDate: birthDate == null ? null : JstDate.parse(birthDate),
      bodyNote: field<String>('bodyNote'),
    ),
  );
}

/// 作るプロフィールのドキュメント。作った時刻・保存した時刻はサーバーの時刻
/// （ルールの `request.time`）にする。
Map<String, Object?> newCustomerToFirestore(
  ProfileFields fields, {
  required int memberNumber,
}) => {
  'memberNumber': memberNumber,
  ..._fieldsToFirestore(fields),
  'createdAt': FieldValue.serverTimestamp(),
  'updatedAt': FieldValue.serverTimestamp(),
};

/// 保存するときに書き換える項目（#134 要件 39）。会員番号と作った時刻は含めない。
/// 保存した時刻はサーバーの時刻（ルールの `request.time`）にする。
Map<String, Object?> customerUpdateToFirestore(ProfileFields fields) => {
  ..._fieldsToFirestore(fields),
  'updatedAt': FieldValue.serverTimestamp(),
};

Map<String, Object?> _fieldsToFirestore(ProfileFields fields) => {
  'lastName': fields.lastName,
  'firstName': fields.firstName,
  'lastNameKana': fields.lastNameKana,
  'firstNameKana': fields.firstNameKana,
  'phoneNumber': fields.phoneNumber,
  'birthDate': fields.birthDate?.toIsoString(),
  'bodyNote': fields.bodyNote,
};

/// これから作るプロフィールに付ける会員番号。次の会員番号のドキュメント（[counter]）の
/// `next`。ドキュメントがないときは 1（技術的な決定 2）。
int memberNumberToAssign(Map<String, Object?>? counter) =>
    switch (counter?['next']) {
      final int next => next,
      null when counter == null => 1,
      final value => throw FormatException('次の会員番号が読めません', value),
    };
