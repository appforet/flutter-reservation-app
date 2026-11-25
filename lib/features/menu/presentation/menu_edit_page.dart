import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_labeled_text_field.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';
import 'package:reservation_app/features/menu/domain/menu_input.dart';
import 'package:reservation_app/features/menu/presentation/menu_admin_providers.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_view.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// メニュー登録の画面の Key（文言の変更で壊れないもの）。
abstract final class MenuEditKeys {
  static const name = Key('menuEdit.name');
  static const price = Key('menuEdit.price');
  static const save = Key('menuEdit.save');
  static const saving = Key('menuEdit.saving');
  static const delete = Key('menuEdit.delete');

  /// 所要時間の [minutes] 分の切り替えボタン。
  static Key duration(int minutes) => ValueKey('menuEdit.duration:$minutes');

  /// 画像の一覧の [image] の項目。
  static Key image(MenuImage image) =>
      ValueKey('menuEdit.image:${image.imageKey}');
}

/// メニュー登録。追加（`/staff/menus/new`）と編集（`/staff/menus/:menuId`）。
/// 要件 54・55・59〜62、#33 要件 21、#99。
///
/// デザイン案: docs/design/AdminMenuEdit.dc.html
///
/// 画像（同梱の 5 種類から選ぶ）・メニュー名（文字数つき）・所要時間・料金と、
/// 「保存する」を置く。保存済みのメニューには「このメニューを削除」も置く
/// （画像のアップロード・説明文・初回限定・公開は、後続のメニューの Spec で足す。
/// 公開中かは、保存済みの値をそのまま保存し、追加では公開中にする）。
///
/// 保存に成功しても画面は移らず、画面下部に「保存しました」と出す（要件 62）。
/// 削除は確認のあとに行い、成功したらメニュー管理に戻って「削除しました」と出す。
/// 追加の画面は、開いたときに新しいメニューの ID を 1 回だけ決め、保存のやり直しや
/// 続けての保存でも同じ ID に書く（時間切れで失敗と出たのに実は届いていたときも、
/// 同じメニューが 2 つできない）。
class MenuEditPage extends ConsumerStatefulWidget {
  /// [menuId] が `null` なら追加、あればそのメニューの編集。
  const MenuEditPage({required this.menuId, super.key});

  final String? menuId;

  @override
  ConsumerState<MenuEditPage> createState() => _MenuEditPageState();
}

class _MenuEditPageState extends ConsumerState<MenuEditPage> {
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();

  /// 保存先のメニューの ID。追加の画面では、開いたときに決めた新しい ID。
  late final String _menuId;

  /// [_menuId] のメニューが保存済みと分かっているか。分かっていなければ、保存は追加
  /// （すでにあれば書き換え）にする。削除のボタンは、保存済みのときだけ出す。
  late bool _exists = widget.menuId != null;

  /// 削除を始めてから、メニュー管理に戻るまでの間か。この間に、消えたメニューの
  /// 一覧が届いても、「読み込めませんでした」に切り替えない。
  bool _deleting = false;

  /// 画面で入力している内容。編集の画面では、最初の読み込みまでは `null`。
  MenuDraft? _draft;

  /// [_draft] の元にした、保存済みのメニューの内容。
  MenuDraft? _saved;

  @override
  void initState() {
    super.initState();
    _menuId =
        widget.menuId ??
        ref
            .read(menuRepositoryProvider)
            .newMenuId(storeId: ref.read(storeIdProvider));
    if (widget.menuId == null) {
      _show(MenuDraft.empty);
    } else {
      // 届いた値の反映は、描画（build）ではなく、届いたときに行う。
      ref.listenManual(staffMenusProvider, (_, next) {
        if (next case AsyncData(:final value)) _receive(value);
      }, fireImmediately: true);
    }
    _nameController.addListener(
      () => _update((draft) => draft.copyWith(name: _nameController.text)),
    );
    _priceController.addListener(
      () => _update(
        (draft) => draft.copyWith(priceText: _priceController.text),
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  /// 保存済みのメニューの一覧 [menus] が届いたら、編集するメニューを編集の元にする。
  ///
  /// 編集していなければ、届いた値をそのまま出す（他の方が変えた内容も反映する）。
  /// 編集の途中なら、入力した内容を消さない。
  void _receive(List<Menu> menus) {
    final menu = _findMenu(menus);
    if (menu == null) return;
    final saved = MenuDraft.fromMenu(menu);
    if (_draft == null || _draft == _saved) _show(saved);
    _saved = saved;
  }

  Menu? _findMenu(List<Menu> menus) {
    for (final menu in menus) {
      if (menu.id == widget.menuId) return menu;
    }
    return null;
  }

  /// [draft] を画面に出す（入力欄の文字も書き換える）。
  void _show(MenuDraft draft) {
    setState(() => _draft = draft);
    if (_nameController.text != draft.name) _nameController.text = draft.name;
    if (_priceController.text != draft.priceText) {
      _priceController.text = draft.priceText;
    }
  }

  void _update(MenuDraft Function(MenuDraft draft) change) {
    final draft = _draft;
    if (draft == null) return;
    final next = change(draft);
    if (next != draft) setState(() => _draft = next);
  }

  /// 入力 [draft]（保存する値は [input]）を保存する。
  ///
  /// 成功したら、入力を保存した値の形（[MenuDraft.asSaved]）にそろえ、保存済みの内容と
  /// 同じにする。名前の前後の空白や全角の数字のまま残すと、保存済みの内容と食い違って
  /// 「編集の途中」のままになり、他の方が保存した内容が届いても表示が入れ替わらない。
  Future<void> _save(MenuDraft draft, MenuInput input) async {
    final succeeded = await ref
        .read(menuSaverProvider.notifier)
        .save(menuId: _menuId, isNew: !_exists, menu: input);
    if (!succeeded || !mounted) return;
    setState(() => _exists = true);
    final saved = draft.asSaved;
    _saved = saved;
    // 処理中は入力できないので、ふつうは保存した入力のまま。届いた値で入れ替わって
    // いたときは、そちらを残す。
    if (_draft == draft) _show(saved);
  }

  /// 確認のあと、メニューを削除する。成功したらメニュー管理に戻り、「削除しました」と
  /// 出す。失敗の表示は、削除の状態の変化を受けて出す（[build]）。
  Future<void> _delete() async {
    final confirmed = await showDeleteMenuDialog(context);
    if (!confirmed || !mounted) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    setState(() => _deleting = true);
    final succeeded = await ref
        .read(menuDeleterProvider.notifier)
        .delete(menuId: _menuId);
    if (!succeeded) {
      if (mounted) setState(() => _deleting = false);
      return;
    }
    router.go(AppRoutes.staffMenus);
    showAppSnackBarOn(
      messenger,
      l10n.menuDeleted,
      messageKey: WriteFeedbackKeys.succeeded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final saving = ref.watch(menuSaverProvider).isLoading;
    final busy = saving || ref.watch(menuDeleterProvider).isLoading;
    final signOut = ref.read(authServiceProvider).signOutAfterSessionExpired;

    ref
      ..listen(menuSaverProvider, (previous, next) {
        if (previous?.isLoading != true || next.isLoading) return;
        switch (next) {
          case AsyncError(:final error):
            unawaited(
              handleWriteFailure(context, ref, error, signOut: signOut),
            );
          case AsyncData():
            showWriteSucceeded(context, l10n.saved);
          case AsyncLoading():
            break;
        }
      })
      ..listen(menuDeleterProvider, (previous, next) {
        if (previous?.isLoading != true) return;
        if (next case AsyncError(:final error) when !next.isLoading) {
          unawaited(
            handleWriteFailure(
              context,
              ref,
              error,
              signOut: signOut,
              failedMessage: l10n.deleteFailed,
            ),
          );
        }
      });

    final menus = widget.menuId == null ? null : ref.watch(staffMenusProvider);
    // 入力の欄と「保存する」を出すか。追加なら出す。編集なら、メニューの一覧を
    // 読み込めて、そのメニューがあるときだけ出す（削除の途中は、消えても出したまま）。
    final formShown =
        menus == null ||
        (AsyncSection.showsData(menus) &&
            (_deleting || _findMenu(menus.requireValue) != null));
    return Scaffold(
      appBar: AppTopBar(
        title: l10n.menuEditorTitle,
        titleBadge: l10n.adminBadge,
        onBack: () => context.go(AppRoutes.staffMenus),
      ),
      body: menus == null
          ? _form(saving: saving, busy: busy)
          : AsyncSection(
              value: menus,
              onRetry: () => ref.invalidate(staffMenusProvider),
              // ないメニュー（URL の誤りなど）は、読み込めなかったものとして扱う。
              data: (_) => formShown
                  ? _form(saving: saving, busy: busy)
                  : LoadFailedSection(
                      onRetry: () => ref.invalidate(staffMenusProvider),
                    ),
            ),
    );
  }

  /// 入力の欄と、「保存する」「このメニューを削除」。
  ///
  /// [saving] は保存の処理中、[busy] は保存か削除の処理中（入力もボタンも押せない）。
  Widget _form({required bool saving, required bool busy}) {
    final draft = _draft;
    // 値が届いた直後で、まだ反映していない間は、読み込み中のままにする。
    if (draft == null) return const LoadingSection();
    final l10n = AppLocalizations.of(context);
    final enabled = !busy;
    final input = draft.toInput();
    final save = AppPrimaryButton(
      key: MenuEditKeys.save,
      label: l10n.saveButton,
      loading: saving,
      onPressed: input == null || busy
          ? null
          : () => unawaited(_save(draft, input)),
    );
    return ListView(
      // 下は、浮いたタブバーのぶんの余白（外枠が渡す）を足す。
      padding: AppSizes.pagePadding.add(
        EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      ),
      children: [
        _ImageSelect(
          selected: draft.image,
          onSelected: enabled
              ? (image) => _update((d) => d.copyWith(image: image))
              : null,
        ),
        const SizedBox(height: AppSizes.menuEditSectionGap),
        _NameField(
          controller: _nameController,
          draft: draft,
          enabled: enabled,
        ),
        const SizedBox(height: AppSizes.formGap),
        _DurationSelect(
          selected: draft.durationMinutes,
          onSelected: enabled
              ? (minutes) =>
                    _update((d) => d.copyWith(durationMinutes: minutes))
              : null,
        ),
        const SizedBox(height: AppSizes.formGap),
        _PriceField(
          controller: _priceController,
          draft: draft,
          enabled: enabled,
        ),
        const SizedBox(height: AppSizes.menuEditSectionGap),
        // 処理中の進行表示の Key は、処理中だけ付ける。
        if (saving)
          KeyedSubtree(key: MenuEditKeys.saving, child: save)
        else
          save,
        if (_exists) ...[
          const SizedBox(height: AppSizes.textButtonGap),
          _DeleteButton(onPressed: busy ? null : () => unawaited(_delete())),
        ],
        // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
        const SnackBarInsetSpacer(),
      ],
    );
  }
}

/// 「このメニューを削除」。差し色の文字だけのボタン。
class _DeleteButton extends StatelessWidget {
  const _DeleteButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      key: MenuEditKeys.delete,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accent,
        minimumSize: const Size.fromHeight(AppSizes.textButtonHeight),
        textStyle: const TextStyle(
          fontFamily: AppFonts.body,
          fontSize: AppSizes.textButtonFontSize,
          fontWeight: FontWeight.w700,
        ),
      ),
      onPressed: onPressed,
      child: Text(AppLocalizations.of(context).deleteMenuButton),
    );
  }
}

/// メニューの削除の確認を出す。「削除する」なら `true`、「戻る」やダイアログの外を
/// 押して閉じたときは `false` を返す。
Future<bool> showDeleteMenuDialog(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => const DeleteMenuDialog(),
    ) ??
    false;

/// メニューの削除の確認。本文は「このメニューを削除しますか？」と補足、選択肢は
/// 「戻る」「削除する」（キャンセルの確認と同じ形。「削除する」はエラーの色）。
class DeleteMenuDialog extends StatelessWidget {
  const DeleteMenuDialog({super.key});

  static const backKey = Key('deleteMenu.back');
  static const confirmKey = Key('deleteMenu.confirm');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.deleteMenuConfirm),
      content: Text(l10n.deleteMenuConfirmNote),
      actions: [
        TextButton(
          key: backKey,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.back),
        ),
        TextButton(
          key: confirmKey,
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(
            l10n.deleteMenuConfirmAction,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

/// メニュー名の入力欄（必須）。下に文字数を「4/30」の形で出す。
///
/// 文字数は、保存する値（前後の空白を除いたもの）を、ルールと同じ UTF-16 の単位で数える。
/// Material の `maxLength` は見た目の文字（書記素）で数えて、ルールと合わないので使わない。
class _NameField extends StatelessWidget {
  const _NameField({
    required this.controller,
    required this.draft,
    required this.enabled,
  });

  final TextEditingController controller;
  final MenuDraft draft;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final counter = l10n.menuNameCounter(
      draft.trimmedName.length,
      menuNameMaxLength,
    );
    // 空のときは、まだ入力していないだけなので、エラーの色にはしない（保存できないだけ）。
    final error = switch (validateMenuName(draft.trimmedName)) {
      MenuNameError.tooLong || MenuNameError.invalidCharacter => true,
      MenuNameError.empty || null => false,
    };
    return AppLabeledTextField(
      label: l10n.menuNameLabel,
      fieldKey: MenuEditKeys.name,
      controller: controller,
      isRequired: true,
      enabled: enabled,
      textInputAction: TextInputAction.next,
      // 文字数は、ふだんは補足の文、多すぎるときはエラーの文として出す。
      helperText: error ? null : counter,
      errorText: error ? counter : null,
    );
  }
}

/// 料金（税込）の入力欄（必須）。右に「円」。0 以上の整数でなければエラーの色にする。
class _PriceField extends StatelessWidget {
  const _PriceField({
    required this.controller,
    required this.draft,
    required this.enabled,
  });

  final TextEditingController controller;
  final MenuDraft draft;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final error =
        draft.priceText.trim().isNotEmpty &&
        parseMenuPrice(draft.priceText) == null;
    return AppLabeledTextField(
      label: l10n.menuPriceLabel,
      fieldKey: MenuEditKeys.price,
      controller: controller,
      isRequired: true,
      enabled: enabled,
      keyboardType: TextInputType.number,
      // 文は出さず、入力欄をエラーの色にするだけにする（今の画面と同じ）。
      errorText: error ? '' : null,
      suffixIcon: SizedBox.square(
        dimension: AppSizes.tapTarget,
        child: Center(
          child: Text(
            l10n.menuPriceSuffix,
            style: const TextStyle(
              fontSize: AppSizes.inputSuffixFontSize,
              color: AppColors.sub,
            ),
          ),
        ),
      ),
    );
  }
}

/// 画像の一覧（#33 要件 21）。同梱の 5 種類だけを並べ、「指定しない」は置かない。
class _ImageSelect extends StatelessWidget {
  const _ImageSelect({required this.selected, required this.onSelected});

  final MenuImage? selected;
  final ValueChanged<MenuImage>? onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _Fieldset(
      label: l10n.menuImageLabel,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSizes.imageOptionGap,
        children: [
          for (final image in MenuImage.selectable)
            Expanded(
              child: _ImageOption(
                key: MenuEditKeys.image(image),
                image: image,
                selected: image == selected,
                onTap: onSelected == null ? null : () => onSelected!(image),
              ),
            ),
        ],
      ),
    );
  }
}

/// 画像の一覧の 1 つ。選んでいるものは枠を太くし、右上にチェックの印を付ける。
class _ImageOption extends StatelessWidget {
  const _ImageOption({
    required this.image,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final MenuImage image;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const radius = BorderRadius.all(
      Radius.circular(AppSizes.imageOptionRadius),
    );
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Column(
          spacing: AppSizes.imageOptionLabelGap,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: selected ? AppColors.primary : AppColors.line,
                      width: selected
                          ? AppSizes.imageOptionSelectedBorderWidth
                          : 1,
                    ),
                  ),
                  child: MenuImageView(image: image),
                ),
                if (selected)
                  Positioned(
                    top: -AppSizes.imageOptionCheckSize / 4,
                    right: -AppSizes.imageOptionCheckSize / 4,
                    child: Container(
                      width: AppSizes.imageOptionCheckSize,
                      height: AppSizes.imageOptionCheckSize,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.surface,
                          width: AppSizes.imageOptionCheckBorderWidth,
                        ),
                      ),
                      child: const Icon(
                        Icons.check,
                        size: AppSizes.imageOptionCheckIconSize,
                        color: AppColors.onp,
                      ),
                    ),
                  ),
              ],
            ),
            // 幅の狭い端末では 1 マスに収まらない名前（「ストレッチ」など）があるので、
            // はみ出して隣に重ならないよう、収まる大きさまで縮める。
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                l10n.menuImageName(image),
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: AppSizes.imageOptionLabelFontSize,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? AppColors.pd : AppColors.sub,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 所要時間の切り替えボタン。30 分・60 分・90 分・120 分からしか選べない（要件 54）。
///
/// 選んでいない（新しいメニュー）、または選択肢にない値が保存されているときは、
/// どれも選ばれていない状態で出す。選んでいるものをもう一度押しても、選んでいない
/// 状態には戻さない。
class _DurationSelect extends StatelessWidget {
  const _DurationSelect({required this.selected, required this.onSelected});

  final int? selected;
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final onSelected = this.onSelected;
    return _Fieldset(
      label: l10n.menuDurationLabel,
      child: Container(
        padding: const EdgeInsets.all(AppSizes.segmentedPadding),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.line),
          borderRadius: const BorderRadius.all(
            Radius.circular(AppSizes.segmentedRadius),
          ),
        ),
        child: Row(
          spacing: AppSizes.segmentedPadding,
          children: [
            for (final minutes in menuDurationOptions)
              Expanded(
                child: _Segment(
                  key: MenuEditKeys.duration(minutes),
                  label: l10n.menuDuration(minutes),
                  selected: minutes == selected,
                  onTap: onSelected == null ? null : () => onSelected(minutes),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 切り替えボタンの 1 つ。選んでいるものは、メインの色の地に白の文字。
class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(AppSizes.segmentRadius));
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      button: true,
      enabled: onTap != null,
      child: Material(
        color: selected ? AppColors.primary : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            child: Center(
              child: Text(
                label,
                softWrap: false,
                style: TextStyle(
                  fontSize: AppSizes.segmentFontSize,
                  fontWeight: FontWeight.w700,
                  color: selected ? AppColors.onp : AppColors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 見出しと、その下の選択の部品。見出しは入力欄のラベルと同じ形にする。
class _Fieldset extends StatelessWidget {
  const _Fieldset({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSizes.fieldGap,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: AppSizes.fieldLabelFontSize,
          fontWeight: FontWeight.w700,
          color: AppColors.ink,
        ),
      ),
      child,
    ],
  );
}

/// メニューの画像の名前（画像の一覧の下に出す）。
extension MenuImageName on AppLocalizations {
  String menuImageName(MenuImage image) => switch (image) {
    MenuImage.fullBody => menuImageFullBody,
    MenuImage.shoulderNeck => menuImageShoulderNeck,
    MenuImage.lowerBack => menuImageLowerBack,
    MenuImage.legs => menuImageLegs,
    MenuImage.stretch => menuImageStretch,
    // 既定の画像は一覧に出さない（スタッフは選べない）。
    MenuImage.fallback => '',
  };
}
