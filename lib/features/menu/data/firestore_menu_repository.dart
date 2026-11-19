import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/core/firebase/firestore_write.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_input.dart';
import 'package:reservation_app/features/menu/domain/menu_repository.dart';

/// [MenuRepository] を Firestore で実装したもの。
///
/// 書き込みは `runTransaction` で行う（技術的な決定 9）。オフラインでは失敗し、
/// あとで送り直されない。
class FirestoreMenuRepository implements MenuRepository {
  FirestoreMenuRepository({
    required FirebaseFirestore firestore,
    required AppLogger logger,
  }) : _firestore = firestore,
       _logger = logger;

  final FirebaseFirestore _firestore;
  final AppLogger _logger;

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
            ], onInvalid: _logger.error),
          );

  @override
  Stream<List<Menu>> watchAllMenus({required String storeId}) => _firestore
      .collection('stores/$storeId/menus')
      .orderBy('createdAt')
      .snapshots()
      .map(
        (snapshot) => menusFromFirestore([
          for (final doc in snapshot.docs) (id: doc.id, data: doc.data()),
        ], onInvalid: _logger.error),
      );

  @override
  Future<String> addMenu({
    required String storeId,
    required MenuInput menu,
  }) async {
    // ID はアプリが先に決める（自動で振られる ID と同じ形。ルールの isId を満たす）。
    final ref = _firestore.collection('stores/$storeId/menus').doc();
    await _runTransaction(
      (transaction) => transaction.set(ref, {
        ...menuToFirestore(menu),
        // ルールは request.time と同じであることを確かめる。
        'createdAt': FieldValue.serverTimestamp(),
      }),
    );
    return ref.id;
  }

  @override
  Future<void> updateMenu({
    required String storeId,
    required String menuId,
    required MenuInput menu,
  }) {
    final ref = _firestore.doc('stores/$storeId/menus/$menuId');
    // update は、書かない項目（createdAt と、画像を選んでいないときの imageKey）を残す。
    // ないメニューの更新は失敗する（not-found。書き込みの失敗として扱う）。
    return _runTransaction(
      (transaction) => transaction.update(ref, menuToFirestore(menu)),
    );
  }

  @override
  Future<Menu?> fetchMenu({
    required String storeId,
    required String menuId,
  }) async {
    final doc = await _firestore.doc('stores/$storeId/menus/$menuId').get();
    final data = doc.data();
    return data == null ? null : _menuOrNull(doc.id, data, _logger.error);
  }

  /// 書き込みを 1 回のトランザクションで行う。失敗はドメインのエラーにして投げる。
  Future<void> _runTransaction(void Function(Transaction transaction) write) =>
      runFirestoreWrite(
        () => _firestore.runTransaction<void>(
          (transaction) async => write(transaction),
          timeout: firestoreWriteTimeout,
        ),
      );
}

/// [MenuInput] を、Firestore のメニューのドキュメントの項目にする（`createdAt` を除く）。
///
/// 画像を選んでいなければ `imageKey` を書かない（#33 要件 21）。
Map<String, Object?> menuToFirestore(MenuInput menu) => {
  'name': menu.name,
  'durationMinutes': menu.durationMinutes,
  'priceYen': menu.priceYen,
  'isPublished': menu.isPublished,
  'imageKey': ?menu.image?.imageKey,
};

/// `createdAt` の順に読んだメニューのドキュメントを、非公開のものも含めて順に残す。
/// スタッフのメニュー一覧に使う。形のおかしいメニューは外して [onInvalid] に知らせる。
List<Menu> menusFromFirestore(
  List<({String id, Map<String, Object?> data})> docs, {
  void Function(String message) onInvalid = _ignore,
}) => [
  for (final doc in docs) ?_menuOrNull(doc.id, doc.data, onInvalid),
];

/// `createdAt` の順に読んだメニューのドキュメントから、公開中のものだけを順に残す。
///
/// 形のおかしいメニューは外して [onInvalid] に知らせる。1 件のために、ほかの
/// メニューまで読めなくしない。
List<Menu> publishedMenusFromFirestore(
  List<({String id, Map<String, Object?> data})> docs, {
  void Function(String message) onInvalid = _ignore,
}) => [
  for (final doc in docs)
    if (doc.data['isPublished'] == true)
      ?_menuOrNull(doc.id, doc.data, onInvalid),
];

Menu? _menuOrNull(
  String id,
  Map<String, Object?> data,
  void Function(String message) onInvalid,
) {
  final menu = menuFromFirestore(id, data);
  if (menu == null) onInvalid('メニュー $id の形が正しくないので、表示しません');
  return menu;
}

/// Firestore のメニューのドキュメントを [Menu] に変換する。形が正しくなければ `null`。
Menu? menuFromFirestore(String id, Map<String, Object?> data) {
  if (data case {
    'name': final String name,
    'durationMinutes': final num durationMinutes,
    'priceYen': final num priceYen,
    'isPublished': final bool isPublished,
  }) {
    return Menu(
      id: id,
      name: name,
      durationMinutes: durationMinutes.toInt(),
      priceYen: priceYen.toInt(),
      isPublished: isPublished,
      // 文字列でない値は、知らない値として既定の画像にする（#33 要件 20）。
      imageKey: switch (data['imageKey']) {
        final String key => key,
        _ => null,
      },
    );
  }
  return null;
}

void _ignore(String message) {}
