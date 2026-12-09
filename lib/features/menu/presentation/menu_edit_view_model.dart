import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/write_state.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_input.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'menu_edit_view_model.freezed.dart';
part 'menu_edit_view_model.g.dart';

/// メニュー登録の画面（`MenuEditPage`）に出す値。
@freezed
abstract class MenuEditUiState with _$MenuEditUiState {
  const factory MenuEditUiState({
    /// メニューの一覧の読み込みの状態。追加の画面では読まないので `null`。
    AsyncValue<List<Menu>>? menus,

    /// 画面で入力している内容。編集の画面では、最初の読み込みまでは `null`。
    MenuDraft? draft,

    /// 保存先のメニューが保存済みと分かっているか。分かっていなければ、保存は追加
    /// （すでにあれば書き換え）にする。削除のボタンは、保存済みのときだけ出す。
    @Default(false) bool exists,

    /// 一覧に、編集するメニューがあるか。削除を始めてからメニュー管理に戻るまでの間は、
    /// 消えた一覧が届いても `true` のままにする（「読み込めませんでした」に切り替えない）。
    @Default(false) bool hasMenu,

    /// 保存済みのメニュー名（削除の確認の題名に出す。入力の途中の名前ではない）。
    @Default('') String savedName,

    /// メニュー名の文字数。保存する値（前後の空白を除いたもの）を、ルールと同じ
    /// UTF-16 の単位で数える。
    @Default(0) int nameLength,

    /// メニュー名が長すぎるか、使えない文字を含むか（空は、まだ入力していないだけなので
    /// 誤りにしない）。
    @Default(false) bool nameInvalid,

    /// 料金が、入れてあって 0 以上の整数でないか。
    @Default(false) bool priceInvalid,

    /// 「保存する」を押せるか（入力が保存できて、保存・削除の処理中でない）。
    @Default(false) bool canSave,

    /// 保存の処理中か。
    @Default(false) bool saving,

    /// 削除の処理中か（保存の処理中とは別に持つ）。
    @Default(false) bool deleting,

    /// 削除が失敗と出たあとで、メニューの消えた一覧が届いたか。時間切れで失敗と出ても、
    /// 実はサーバーに届いていることがある。画面は、これを見てメニュー管理に戻り、
    /// [MenuEditViewModel.leaveAfterDeleted] を呼ぶ。
    @Default(false) bool deletedAfterFailure,
  }) = _MenuEditUiState;
  const MenuEditUiState._();

  /// 保存か削除の処理中か（入力もボタンも押せない）。
  bool get busy => saving || deleting;
}

/// 「保存する」の結果（#202 要件 14）。
@freezed
sealed class MenuSaveResult with _$MenuSaveResult {
  /// 保存できた。
  const factory MenuSaveResult.succeeded() = MenuSaveSucceeded;

  /// 書き込みに失敗した。[error] は `WriteException`（認証の失効を含む）。
  const factory MenuSaveResult.failed(Object error) = MenuSaveFailed;
}

/// 「このメニューを削除」の結果（#202 要件 14）。
@freezed
sealed class MenuDeleteResult with _$MenuDeleteResult {
  /// 削除できた。
  const factory MenuDeleteResult.succeeded() = MenuDeleteSucceeded;

  /// 書き込みに失敗した。[error] は `WriteException`（認証の失効を含む）。
  const factory MenuDeleteResult.failed(Object error) = MenuDeleteFailed;

  /// 失敗と出たが、メニューはもう一覧にない（削除は届いていた）。画面が残っていれば
  /// 削除できたものとしてメニュー管理に戻り、残っていなければ失敗 [error] を知らせる。
  const factory MenuDeleteResult.goneAfterFailure(Object error) =
      MenuDeleteGoneAfterFailure;
}

/// メニュー登録の ViewModel（#202 要件 1〜3）。表示する値（[MenuEditUiState]）と、
/// 画面から呼ぶ操作を持つ。
///
/// [menuId]（ルートの引数）が `null` なら追加、あればそのメニューの編集。
/// [page] は、開いた画面ごとに違う値（画面の `State` が作る）。閉じるアニメーションの
/// 間に同じルートをもう一度開いても、前の画面の ID・入力・削除の状態を引き継がない
/// ようにするため（作り直しの前は、これらを画面の `State` ごとに持っていた。PR #219 の
/// レビュー）。
///
/// - 入力欄の文字は画面が持ち、変わるたびに [editName]・[editPrice] で受け取る。
///   入力チェックの結果と、保存できるかどうかは、ここで決める（#202 要件 12）。
/// - 追加の画面は、開いたときに新しいメニューの ID を 1 回だけ決め、保存のやり直しでも
///   同じ ID に書く（時間切れで失敗と出たのに実は届いていたときも、同じメニューが 2 つ
///   できない）。画面は、保存に成功するとメニュー管理に戻るので、続けては保存しない（#241）。
/// - 画面の移動・ダイアログ・通知は、画面が [save]・[delete] の結果を見て出す
///   （#202 要件 13・14）。
@riverpod
class MenuEditViewModel extends _$MenuEditViewModel {
  // 操作で変わる値は、フィールドに持ち、build が走り直すたびに表示する値に入れ直す
  // （#202 技術的な決定 7）。編集の画面の build は、watch しているメニューの一覧が
  // 更新されるたびに走り直すので、そのときに入力・処理中が消えないようにするため。

  /// フィールドの最初の値を入れたか（編集の画面の build は、一覧が届くたびに走り直す）。
  bool _started = false;

  /// 保存先のメニューの ID。追加の画面では、開いたときに決めた新しい ID。
  late String _targetId;

  late bool _exists;

  /// 画面で入力している内容。
  MenuDraft? _draft;

  /// [_draft] の元にした、保存済みのメニューの内容。
  MenuDraft? _saved;

  /// 最後に読んだメニューの一覧（追加の画面では `null`）。
  AsyncValue<List<Menu>>? _menus;

  bool _saving = false;

  /// 削除の処理中か。
  bool _deleteBusy = false;

  /// 削除を始めてから、メニュー管理に戻るまでの間か。この間に、消えたメニューの
  /// 一覧が届いても、「読み込めませんでした」に切り替えない。
  bool _removing = false;

  /// 削除が失敗と出たか（認証の失効を除く）。そのあとメニューの消えた一覧が届いたら、
  /// 削除できたものとする（[MenuEditUiState.deletedAfterFailure]）。
  bool _deleteFailed = false;

  /// 認証のサービスと記録。画面を閉じたあと（ViewModel が破棄されたあと）に
  /// [signOutAfterSessionExpired] が呼ばれても動くよう、build で先に取り出しておく。
  late AuthService _authService;
  late AppLogger _logger;

  @override
  MenuEditUiState build(String? menuId, Object page) {
    _authService = ref.read(authServiceProvider);
    _logger = ref.read(appLoggerProvider);
    if (!_started) {
      _started = true;
      _exists = menuId != null;
      _targetId =
          menuId ??
          ref
              .read(menuRepositoryProvider)
              .newMenuId(storeId: ref.read(storeIdProvider));
      if (menuId == null) _draft = MenuDraft.empty;
    }
    if (menuId != null) {
      final menus = ref.watch(staffMenusProvider);
      _menus = menus;
      if (menus case AsyncData(:final value)) _receive(value);
    }
    return _compose();
  }

  /// 保存済みのメニューの一覧 [menus] が届いたら、編集するメニューを編集の元にする。
  ///
  /// 編集していなければ、届いた値をそのまま出す（他の方が変えた内容も反映する）。
  /// 編集の途中なら、入力した内容を消さない。
  void _receive(List<Menu> menus) {
    final menu = _findMenu(menus);
    if (menu == null) return;
    final saved = MenuDraft.fromMenu(menu);
    if (_draft == null || _draft == _saved) _draft = saved;
    _saved = saved;
  }

  /// [menus] から、保存先のメニューを探す。ルートの引数（[menuId]）ではなく保存先の ID で
  /// 探す。追加の画面では、ルートの引数は `null` だが、保存したメニューは一覧にある（#217）。
  Menu? _findMenu(List<Menu> menus) {
    for (final menu in menus) {
      if (menu.id == _targetId) return menu;
    }
    return null;
  }

  MenuEditUiState _compose() {
    final draft = _draft;
    final menus = _menus;
    final menuList = menus?.value;
    final menu = menuList == null ? null : _findMenu(menuList);
    final busy = _saving || _deleteBusy;
    return MenuEditUiState(
      menus: menus,
      draft: draft,
      exists: _exists,
      hasMenu: _removing || menu != null,
      savedName: _saved?.name ?? '',
      nameLength: draft?.trimmedName.length ?? 0,
      nameInvalid: switch (draft == null
          ? null
          : validateMenuName(draft.trimmedName)) {
        MenuNameError.tooLong || MenuNameError.invalidCharacter => true,
        MenuNameError.empty || null => false,
      },
      priceInvalid:
          draft != null &&
          draft.priceText.trim().isNotEmpty &&
          parseMenuPrice(draft.priceText) == null,
      canSave: !busy && draft?.toInput() != null,
      saving: _saving,
      deleting: _deleteBusy,
      deletedAfterFailure:
          _deleteFailed && menus is AsyncData<List<Menu>> && menu == null,
    );
  }

  void _update(MenuDraft Function(MenuDraft draft) change) {
    final draft = _draft;
    if (draft == null) return;
    final next = change(draft);
    if (next == draft) return;
    _draft = next;
    state = _compose();
  }

  /// メニュー名の入力欄が [text] になった。
  void editName(String text) => _update((d) => d.copyWith(name: text));

  /// 料金の入力欄が [text] になった。
  void editPrice(String text) => _update((d) => d.copyWith(priceText: text));

  /// 所要時間に [minutes] 分を選んだ。
  void selectDuration(int minutes) =>
      _update((d) => d.copyWith(durationMinutes: minutes));

  /// 今の入力を保存する（要件 62）。保存済みでなければ追加（すでにあれば書き換え）、
  /// 保存済みなら編集。
  ///
  /// 成功したら、入力を保存した値の形（[MenuDraft.asSaved]）にそろえ、保存済みの内容と
  /// 同じにする。名前の前後の空白や全角の数字のまま残すと、保存済みの内容と食い違って
  /// 「編集の途中」のままになり、他の方が保存した内容が届いても表示が入れ替わらない。
  ///
  /// 保存の処理中（二度押し）や、入力が保存できないときは、何もせず `null` を返す。
  /// 保存の間に画面が閉じて ViewModel が破棄されても、書き込みは続け、結果を返す
  /// （失敗は画面が知らせる。#87 要件 36）。
  Future<MenuSaveResult?> save() async {
    // 二度押しは、ここで止める（#202 要件 15）。
    if (_saving) return null;
    final draft = _draft;
    final input = draft?.toInput();
    if (draft == null || input == null) return null;
    final menuId = _targetId;
    final isNew = !_exists;
    // 書き込みの間に画面が閉じて、ViewModel が破棄されることがあるので、先に取り出しておく。
    final repository = ref.read(menuRepositoryProvider);
    final storeId = ref.read(storeIdProvider);
    _saving = true;
    state = _compose();
    final result = await runWriteForState(
      logger: _logger,
      failureMessage: isNew
          ? 'メニュー $menuId を追加できませんでした'
          : 'メニュー $menuId を保存できませんでした',
      write: () => isNew
          ? repository.addMenu(storeId: storeId, menuId: menuId, menu: input)
          : repository.updateMenu(
              storeId: storeId,
              menuId: menuId,
              menu: input,
            ),
    );
    if (result case AsyncError(:final error)) {
      if (ref.mounted) {
        _saving = false;
        state = _compose();
      }
      return MenuSaveFailed(error);
    }
    if (ref.mounted) {
      _saving = false;
      _exists = true;
      final saved = draft.asSaved;
      _saved = saved;
      // 処理中は入力できないので、ふつうは保存した入力のまま。届いた値で入れ替わって
      // いたときは、そちらを残す。
      if (_draft == draft) _draft = saved;
      state = _compose();
    }
    return const MenuSaveSucceeded();
  }

  /// メニューを削除する（#99）。確認は、呼ぶ前に画面が出す。
  ///
  /// 削除の処理中（二度押し）は、何もせず `null` を返す。削除の間に画面が閉じて
  /// ViewModel が破棄されても、書き込みは続け、結果を返す。
  Future<MenuDeleteResult?> delete() async {
    if (_deleteBusy) return null;
    final menuId = _targetId;
    // 書き込みの間に画面が閉じて、ViewModel が破棄されることがあるので、先に取り出しておく。
    final repository = ref.read(menuRepositoryProvider);
    final storeId = ref.read(storeIdProvider);
    _deleteBusy = true;
    _removing = true;
    _deleteFailed = false;
    state = _compose();
    final result = await runWriteForState(
      logger: _logger,
      failureMessage: 'メニュー $menuId を削除できませんでした',
      write: () => repository.deleteMenu(storeId: storeId, menuId: menuId),
    );
    if (!ref.mounted) {
      return switch (result) {
        AsyncError(:final error) => MenuDeleteFailed(error),
        _ => const MenuDeleteSucceeded(),
      };
    }
    _deleteBusy = false;
    if (result case AsyncError(:final error)) {
      final expired = error is WriteSessionExpiredException;
      // 失敗と出たが、メニューがもう一覧にないなら、削除は届いていた。
      if (!expired && _alreadyGone()) {
        state = _compose();
        return MenuDeleteGoneAfterFailure(error);
      }
      _removing = false;
      _deleteFailed = !expired;
      state = _compose();
      return MenuDeleteFailed(error);
    }
    state = _compose();
    return const MenuDeleteSucceeded();
  }

  /// 今ある一覧に、このメニューがないか（一覧をまだ読めていなければ `false`）。
  bool _alreadyGone() {
    final menus = ref.read(staffMenusProvider).value;
    return menus != null && _findMenu(menus) == null;
  }

  /// 失敗と出た削除が、実はサーバーに届いていたので、画面がメニュー管理に戻る
  /// （[MenuEditUiState.deletedAfterFailure] を見て呼ぶ）。戻るまでの間は、入力の欄を
  /// 出したままにする。
  void leaveAfterDeleted() {
    _deleteFailed = false;
    _removing = true;
    state = _compose();
  }

  /// 書き込みで認証の失効が分かったあとに、ログアウトする（D-11 を閉じたあと。
  /// 画面が `WriteFailureHandler` に渡す。#202 要件 13）。
  ///
  /// 書き込みの間に画面を閉じても呼べる（`ref` を使わない）。失敗は記録して、そのまま
  /// 投げる（`WriteFailureHandler` が保存できなかったことを知らせる）。
  Future<void> signOutAfterSessionExpired() async {
    try {
      await _authService.signOutAfterSessionExpired();
    } on Object catch (error, stackTrace) {
      _logger.error(
        '認証の失効のあと、ログアウトできませんでした',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// メニューの一覧を読み直す（「再試行」）。
  void retry() => ref.invalidate(staffMenusProvider);
}
