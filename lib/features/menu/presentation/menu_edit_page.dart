import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';
import 'package:reservation_app/features/menu/domain/menu_input.dart';
import 'package:reservation_app/features/menu/presentation/menu_admin_providers.dart';
import 'package:reservation_app/features/menu/presentation/menu_image_view.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// メニューの追加・編集の画面の Key（文言の変更で壊れないもの）。
abstract final class MenuEditKeys {
  static const name = Key('menuEdit.name');
  static const price = Key('menuEdit.price');
  static const published = Key('menuEdit.published');
  static const save = Key('menuEdit.save');
  static const saving = Key('menuEdit.saving');

  /// 所要時間の [minutes] 分の切り替えボタン。
  static Key duration(int minutes) => ValueKey('menuEdit.duration:$minutes');

  /// 画像の一覧の [image] の項目。
  static Key image(MenuImage image) =>
      ValueKey('menuEdit.image:${image.imageKey}');
}

/// メニューの追加（`/staff/settings/menus/new`）と編集（`/staff/settings/menus/:menuId`）。
/// 要件 54・55・59〜62、#33 要件 21。
///
/// 名前（文字数つき）・画像・所要時間・料金・公開中のスイッチと、「保存する」を置く。
/// 保存に成功しても画面は移らず、画面下部に「保存しました」と出す（要件 62）。
/// 追加の画面で一度保存したあとは、同じ画面での保存は、そのメニューの編集になる
/// （続けて押しても、同じメニューが 2 つできない）。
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

  /// 保存先のメニューの ID。追加の画面では、最初に保存するまで `null`。
  late String? _menuId = widget.menuId;

  /// 画面で入力している内容。編集の画面では、最初の読み込みまでは `null`。
  MenuDraft? _draft;

  /// [_draft] の元にした、保存済みのメニューの内容。
  MenuDraft? _saved;

  @override
  void initState() {
    super.initState();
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

  Future<void> _save(MenuInput input) async {
    final savedId = await ref
        .read(menuSaverProvider.notifier)
        .save(menuId: _menuId, menu: input);
    if (savedId != null && mounted) setState(() => _menuId = savedId);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final saving = ref.watch(menuSaverProvider).isLoading;

    ref.listen(menuSaverProvider, (previous, next) {
      if (previous?.isLoading != true || next.isLoading) return;
      switch (next) {
        case AsyncError(:final error):
          unawaited(handleWriteFailure(context, ref, error));
        case AsyncData():
          showWriteSucceeded(context, l10n.saved);
        case AsyncLoading():
          break;
      }
    });

    final title = widget.menuId == null
        ? l10n.menuNewTitle
        : l10n.menuEditTitle;
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: const [AccountMenuButton()],
      ),
      body: widget.menuId == null
          ? _form(saving: saving)
          : AsyncSection(
              value: ref.watch(staffMenusProvider),
              onRetry: () => ref.invalidate(staffMenusProvider),
              data: (menus) {
                // ないメニュー（URL の誤りなど）は、読み込めなかったものとして扱う。
                if (_findMenu(menus) == null) {
                  return LoadFailedSection(
                    onRetry: () => ref.invalidate(staffMenusProvider),
                  );
                }
                return _form(saving: saving);
              },
            ),
    );
  }

  Widget _form({required bool saving}) {
    final draft = _draft;
    // 値が届いた直後で、まだ反映していない間は、読み込み中のままにする。
    if (draft == null) return const LoadingSection();
    final input = draft.toInput();
    final enabled = !saving;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            children: [
              _NameField(
                controller: _nameController,
                draft: draft,
                enabled: enabled,
              ),
              const SizedBox(height: 16),
              _ImageSelect(
                selected: draft.image,
                onSelected: enabled
                    ? (image) => _update((d) => d.copyWith(image: image))
                    : null,
              ),
              const SizedBox(height: 20),
              _DurationSelect(
                selected: draft.durationMinutes,
                onSelected: enabled
                    ? (minutes) =>
                          _update((d) => d.copyWith(durationMinutes: minutes))
                    : null,
              ),
              const SizedBox(height: 24),
              _PriceField(
                controller: _priceController,
                draft: draft,
                enabled: enabled,
              ),
              const SizedBox(height: 12),
              _PublishedSwitch(
                value: draft.isPublished,
                onChanged: enabled
                    ? (value) => _update((d) => d.copyWith(isPublished: value))
                    : null,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: _SaveButton(
            saving: saving,
            onPressed: input == null ? null : () => unawaited(_save(input)),
          ),
        ),
      ],
    );
  }
}

/// 名前の入力欄。下に文字数を「4/30」の形で出す。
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
    final colors = Theme.of(context).colorScheme;
    final length = draft.trimmedName.length;
    // 空のときは、まだ入力していないだけなので、エラーの色にはしない（保存できないだけ）。
    final error = switch (validateMenuName(draft.trimmedName)) {
      MenuNameError.tooLong || MenuNameError.invalidCharacter => true,
      MenuNameError.empty || null => false,
    };
    return TextField(
      key: MenuEditKeys.name,
      controller: controller,
      enabled: enabled,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: l10n.menuNameLabel,
        counterText: l10n.menuNameCounter(length, menuNameMaxLength),
        counterStyle: error ? TextStyle(color: colors.error) : null,
        error: error ? const SizedBox.shrink() : null,
      ),
    );
  }
}

/// 料金の入力欄。後ろに「円（税込）」。0 以上の整数でなければエラーの色にする。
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
    return TextField(
      key: MenuEditKeys.price,
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: l10n.menuPriceLabel,
        suffixText: l10n.menuPriceSuffix,
        error: error ? const SizedBox.shrink() : null,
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
        spacing: 8,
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
    final colors = Theme.of(context).colorScheme;
    const radius = BorderRadius.all(Radius.circular(12));
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Column(
          spacing: 4,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: selected ? colors.primary : colors.outlineVariant,
                      width: selected ? 3 : 1,
                    ),
                  ),
                  child: MenuImageView(image: image),
                ),
                if (selected)
                  Positioned(
                    top: -6,
                    right: -6,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.surface, width: 2),
                      ),
                      child: Icon(
                        Icons.check,
                        size: 12,
                        color: colors.onPrimary,
                      ),
                    ),
                  ),
              ],
            ),
            Text(
              l10n.menuImageName(image),
              maxLines: 1,
              overflow: TextOverflow.visible,
              softWrap: false,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 所要時間の切り替えボタン。30 分・60 分・90 分・120 分からしか選べない（要件 54）。
class _DurationSelect extends StatelessWidget {
  const _DurationSelect({required this.selected, required this.onSelected});

  final int? selected;
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final selected = this.selected;
    return _Fieldset(
      label: l10n.menuDurationLabel,
      child: SegmentedButton<int>(
        // 選んでいない（新しいメニュー）、または選択肢にない値が保存されているときは、
        // どれも選ばれていない状態で出す。
        emptySelectionAllowed: true,
        segments: [
          for (final minutes in menuDurationOptions)
            ButtonSegment(
              value: minutes,
              label: Text(
                l10n.menuDuration(minutes),
                key: MenuEditKeys.duration(minutes),
                softWrap: false,
              ),
            ),
        ],
        selected: {
          if (selected != null && menuDurationOptions.contains(selected))
            selected,
        },
        onSelectionChanged: onSelected == null
            ? null
            : (values) {
                // 選んでいるものをもう一度押しても、選んでいない状態には戻さない。
                if (values.isNotEmpty) onSelected!(values.single);
              },
      ),
    );
  }
}

/// 「公開中」のスイッチと説明。
class _PublishedSwitch extends StatelessWidget {
  const _PublishedSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SwitchListTile(
      key: MenuEditKeys.published,
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.menuPublishedLabel),
      subtitle: Text(l10n.menuPublishedDescription),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// 見出しと、その下の選択の部品。
class _Fieldset extends StatelessWidget {
  const _Fieldset({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Text(
        label,
        style: TextStyle(
          fontSize: 14,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      child,
    ],
  );
}

/// 「保存する」。処理中は押せず、進行表示を出す（要件 60）。
class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.saving, required this.onPressed});

  final bool saving;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FilledButton(
      key: MenuEditKeys.save,
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      onPressed: saving ? null : onPressed,
      child: saving
          ? const SizedBox.square(
              key: MenuEditKeys.saving,
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(l10n.saveButton),
    );
  }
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
