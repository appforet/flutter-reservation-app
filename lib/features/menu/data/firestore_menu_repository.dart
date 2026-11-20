import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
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

  CollectionReference<Map<String, Object?>> _menus(String storeId) =>
      _firestore.collection('stores/$storeId/menus');

  @override
  Stream<List<Menu>> watchAllMenus({required String storeId}) => _menus(storeId)
      // 公開中かの絞り込みは、読んだあとに行う（publishedMenusOf）。`where` と `orderBy` を
      // 別の項目にかけると複合インデックスが要るが、メニューは数件なので全件を読んでよい。
      .orderBy('createdAt')
      .snapshots()
      .map(
        (snapshot) => menusFromFirestore([
          for (final doc in snapshot.docs) (id: doc.id, data: doc.data()),
        ], onInvalid: _logger.error),
      );

  @override
  Future<Menu?> fetchMenu({
    required String storeId,
    required String menuId,
  }) async {
    final doc = await _menus(storeId).doc(menuId).get();
    final data = doc.data();
    return data == null ? null : _menuOrNull(doc.id, data, _logger.error);
  }

  @override
  // 自動で振られる ID と同じ形（英数字 20 文字。ルールの isId を満たす）。
  String newMenuId({required String storeId}) => _menus(storeId).doc().id;

  @override
  Future<void> addMenu({
    required String storeId,
    required String menuId,
    required MenuInput menu,
  }) => _save(storeId, menuId, menu, createIfMissing: true);

  @override
  Future<void> updateMenu({
    required String storeId,
    required String menuId,
    required MenuInput menu,
  }) => _save(storeId, menuId, menu, createIfMissing: false);

  /// 保存済みのメニューを読んでから、1 回のトランザクションで書く。
  ///
  /// ないときは、[createIfMissing] なら追加し、そうでなければ失敗にする。
  /// あるときは、[menuToFirestoreReplacing] でドキュメントを丸ごと書き換える。
  Future<void> _save(
    String storeId,
    String menuId,
    MenuInput menu, {
    required bool createIfMissing,
  }) {
    final ref = _menus(storeId).doc(menuId);
    return runFirestoreWrite(
      () => _firestore.runTransaction<void>((transaction) async {
        final current = (await transaction.get(ref)).data();
        if (current == null) {
          if (!createIfMissing) {
            throw WriteNetworkException(
              StateError('メニュー $menuId がないので、保存できません'),
            );
          }
          transaction.set(ref, {
            ...menuToFirestore(menu),
            // ルールは request.time と同じであることを確かめる。
            'createdAt': FieldValue.serverTimestamp(),
          });
          return;
        }
        transaction.set(ref, menuToFirestoreReplacing(menu, current));
      }, timeout: firestoreWriteTimeout),
    );
  }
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

/// 保存済みのメニュー [current] を、[menu] の内容で丸ごと書き換えるときのドキュメント。
///
/// - `createdAt` は [current] の値をそのまま書く（ルールは変えることを許さない）。
/// - 画像を選んでいなければ、[current] の `imageKey`（文字列のとき）を残す。
/// - ルールが許さない項目（開発者が直接書いたものなど）は書かないので、消える。
///
/// `createdAt` が日時でないときは、ルールを満たす書き方がないので
/// [WriteNetworkException] を投げる（認証の失効として扱われてログアウトしないよう、
/// 書き込む前に止める）。
Map<String, Object?> menuToFirestoreReplacing(
  MenuInput menu,
  Map<String, Object?> current,
) {
  final createdAt = current['createdAt'];
  if (createdAt is! Timestamp) {
    throw WriteNetworkException(
      StateError('メニューの createdAt が日時でないので、保存できません: $createdAt'),
    );
  }
  final storedImageKey = current['imageKey'];
  return {
    ...menuToFirestore(menu),
    'createdAt': createdAt,
    if (menu.image == null && storedImageKey is String)
      'imageKey': storedImageKey,
  };
}

/// `createdAt` の順に読んだメニューのドキュメントを、非公開のものも含めて順に残す。
///
/// 形のおかしいメニューは外して [onInvalid] に知らせる。1 件のために、ほかの
/// メニューまで読めなくしない。
List<Menu> menusFromFirestore(
  List<({String id, Map<String, Object?> data})> docs, {
  void Function(String message) onInvalid = _ignore,
}) => [for (final doc in docs) ?_menuOrNull(doc.id, doc.data, onInvalid)];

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
      hasStoredImageKey: data.containsKey('imageKey'),
    );
  }
  return null;
}

void _ignore(String message) {}
