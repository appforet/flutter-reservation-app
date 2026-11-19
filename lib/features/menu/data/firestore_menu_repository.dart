import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_repository.dart';

/// [MenuRepository] を Firestore で実装したもの。
class FirestoreMenuRepository implements MenuRepository {
  FirestoreMenuRepository({required FirebaseFirestore firestore})
    : _firestore = firestore;

  final FirebaseFirestore _firestore;

  @override
  Stream<List<Menu>> watchPublishedMenus({required String storeId}) =>
      _firestore
          .collection('stores/$storeId/menus')
          // `isPublished` の条件は、読んだあとに絞る。`where` と `orderBy` を別の項目に
          // かけると複合インデックスが要るが、メニューは数件なので全件を読んでよい。
          .orderBy('createdAt')
          .snapshots()
          .map(
            (snapshot) => publishedMenusFromFirestore([
              for (final doc in snapshot.docs) (id: doc.id, data: doc.data()),
            ]),
          );
}

/// `createdAt` の順に読んだメニューのドキュメントから、公開中のものだけを順に残す。
List<Menu> publishedMenusFromFirestore(
  List<({String id, Map<String, Object?> data})> docs,
) => [
  for (final doc in docs)
    if (doc.data['isPublished'] == true) menuFromFirestore(doc.id, doc.data),
];

/// Firestore のメニューのドキュメントを [Menu] に変換する。
Menu menuFromFirestore(String id, Map<String, Object?> data) => Menu(
  id: id,
  name: data['name']! as String,
  durationMinutes: (data['durationMinutes']! as num).toInt(),
  priceYen: (data['priceYen']! as num).toInt(),
  isPublished: data['isPublished']! as bool,
  // 文字列でない値は、知らない値として既定の画像にする（#33 要件 20）。
  imageKey: switch (data['imageKey']) {
    final String key => key,
    _ => null,
  },
);
