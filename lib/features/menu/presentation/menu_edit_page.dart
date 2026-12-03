import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_dialog.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_labeled_text_field.dart';
import 'package:reservation_app/core/widgets/app_snack_bar.dart';
import 'package:reservation_app/core/widgets/app_top_bar.dart';
import 'package:reservation_app/core/widgets/async_section.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/core/widgets/write_feedback.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/menu/data/menu_repository.dart';
import 'package:reservation_app/features/menu/domain/menu.dart';
import 'package:reservation_app/features/menu/domain/menu_input.dart';
import 'package:reservation_app/features/menu/presentation/menu_admin_providers.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// メニュー登録の画面の Key（文言の変更で壊れないもの）。
abstract final class MenuEditKeys {
  static const name = Key('menuEdit.name');
  static const price = Key('menuEdit.price');
  static const save = Key('menuEdit.save');
  static const saving = Key('menuEdit.saving');
  static const delete = Key('menuEdit.delete');
  static const imageUpload = Key('menuEdit.imageUpload');

  /// 所要時間の [minutes] 分の切り替えボタン。
  static Key duration(int minutes) => ValueKey('menuEdit.duration:$minutes');
}

/// メニュー登録。追加（`/staff/menus/new`）と編集（`/staff/menus/:menuId`）。
/// 要件 54・55・59〜62、#33 要件 21、#99。
///
/// デザイン案: docs/2-basic-design/design/AdminMenuEdit.dc.html
///
/// 「メニュー画像を追加」の枠・メニュー名（文字数つき）・所要時間・料金と、
/// 「保存する」を置く。保存済みのメニューには「このメニューを削除」も置く。
/// 画像の枠は、押すと「準備中です」と出すだけで、何も保存しない（公開デモに
/// 画像を上げさせないため。アップロードは後続の作業で足す）。説明文・初回限定・
/// 公開は、後続のメニューの Spec で足す。公開中かは、保存済みの値をそのまま保存し、
/// 追加では公開中にする。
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

  /// 削除が失敗と出たか（認証の失効を除く）。時間切れで失敗と出ても、実はサーバーに
  /// 届いていることがある。そのあとメニューの消えた一覧が届いたら、削除できたものとして
  /// メニュー管理に戻す。
  bool _deleteFailed = false;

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
    if (menu == null) {
      if (_deleteFailed) _leaveAfterDeleted();
      return;
    }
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
  ///
  /// 失敗したら、画面を移動せずに知らせる（認証の失効ならダイアログを出してログアウト
  /// する）。保存の間に画面を離れても知らせられるよう、失敗の表示に要るものは先に
  /// 取り出しておく（#87 要件 36）。
  Future<void> _save(MenuDraft draft, MenuInput input) async {
    final l10n = AppLocalizations.of(context);
    final onFailure = WriteFailureHandler.of(
      context,
      ref,
      signOut: ref.read(authServiceProvider).signOutAfterSessionExpired,
    );
    final result = await ref
        .read(menuSaverProvider.notifier)
        .save(menuId: _menuId, isNew: !_exists, menu: input);
    switch (result) {
      case AsyncError(:final error):
        await onFailure(error);
        return;
      case AsyncData():
        break;
      case AsyncLoading() || null:
        return;
    }
    if (!mounted) return;
    showWriteSucceeded(context, l10n.saved);
    setState(() => _exists = true);
    final saved = draft.asSaved;
    _saved = saved;
    // 処理中は入力できないので、ふつうは保存した入力のまま。届いた値で入れ替わって
    // いたときは、そちらを残す。
    if (_draft == draft) _show(saved);
  }

  /// 確認のあと、メニューを削除する。成功したらメニュー管理に戻り、「削除しました」と
  /// 出す。失敗したら画面に残り、失敗を知らせる（認証の失効ならログアウトする）。
  ///
  /// 処理中も、上部バーの戻る・下のタブで画面を離れられる。離れたあとに終わったときは、
  /// メニュー管理には連れ戻さず、結果の通知だけを出す（#99 のレビュー）。
  Future<void> _delete() async {
    // 題名には、入力の途中の名前ではなく、保存済みのメニュー名を出す。
    final confirmed = await showDeleteMenuDialog(
      context,
      menuName: _saved?.name ?? '',
    );
    if (!confirmed || !mounted) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // 画面を離れたあとでも失敗を知らせられるよう、先に取り出しておく。
    final onFailure = WriteFailureHandler.of(
      context,
      ref,
      signOut: ref.read(authServiceProvider).signOutAfterSessionExpired,
      failedMessage: l10n.deleteFailed,
    );
    setState(() {
      _deleting = true;
      _deleteFailed = false;
    });
    final result = await ref
        .read(menuDeleterProvider.notifier)
        .delete(menuId: _menuId);
    switch (result) {
      case null:
        return;
      case AsyncError(:final error):
        final expired = error is WriteSessionExpiredException;
        if (mounted) {
          setState(() {
            _deleting = false;
            _deleteFailed = !expired;
          });
          // 失敗と出たが、メニューがもう一覧にないなら、削除は届いていた。
          if (!expired && _alreadyGone()) {
            _leaveAfterDeleted();
            return;
          }
        }
        await onFailure(error);
      case AsyncData():
        if (mounted) GoRouter.of(context).go(AppRoutes.staffMenus);
        _showDeleted(messenger, l10n);
      case AsyncLoading():
        break;
    }
  }

  /// 今ある一覧に、このメニューがないか（一覧をまだ読めていなければ `false`）。
  bool _alreadyGone() {
    final menus = ref.read(staffMenusProvider).value;
    return menus != null && _findMenu(menus) == null;
  }

  /// 失敗と出た削除が、実はサーバーに届いていたので、メニュー管理に戻す。
  void _leaveAfterDeleted() {
    _deleteFailed = false;
    _deleting = true;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    GoRouter.of(context).go(AppRoutes.staffMenus);
    _showDeleted(messenger, l10n);
  }

  void _showDeleted(ScaffoldMessengerState messenger, AppLocalizations l10n) {
    showAppSnackBarOn(
      messenger,
      l10n.menuDeleted,
      kind: AppToastKind.success,
      messageKey: WriteFeedbackKeys.succeeded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final saving = ref.watch(menuSaverProvider).isLoading;
    final busy = saving || ref.watch(menuDeleterProvider).isLoading;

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
        badge: l10n.adminBadge,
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
      busy: saving,
      busyKey: MenuEditKeys.saving,
      onPressed: input == null || busy
          ? null
          : () => unawaited(_save(draft, input)),
    );
    return ListView(
      // 下は、MediaQuery の下の余白（下のタブの中では 0）を足す。
      padding: AppSizes.pagePadding.add(
        EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      ),
      children: [
        const _ImageUploadBox(),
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

/// メニュー [menuName] の削除の確認を出す。「削除する」なら `true`、「キャンセル」や
/// ダイアログの外を押して閉じたときは `false` を返す。
Future<bool> showDeleteMenuDialog(
  BuildContext context, {
  required String menuName,
}) => showAppDialog(
  context,
  builder: (context) => DeleteMenuDialog(menuName: menuName),
);

/// メニューの削除の確認（A-01）。ゴミ箱のアイコン、題名「「{メニュー名}」を
/// 削除しますか？」、本文「削除すると元に戻せません。…」、ボタン「削除する」（danger）
/// 「キャンセル」。
///
/// デザイン案: docs/2-basic-design/design/DialogsAdmin.dc.html（A-01）
class DeleteMenuDialog extends StatelessWidget {
  const DeleteMenuDialog({required this.menuName, super.key});

  /// 削除するメニューの、保存済みの名前。
  final String menuName;

  static const backKey = Key('deleteMenu.back');
  static const confirmKey = Key('deleteMenu.confirm');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppDialog(
      tone: AppDialogTone.danger,
      icon: AppIconGlyph.trash,
      title: l10n.deleteMenuConfirm(menuName),
      message: l10n.deleteMenuConfirmNote,
      confirmLabel: l10n.deleteMenuConfirmAction,
      cancelLabel: l10n.deleteMenuCancel,
      confirmKey: confirmKey,
      cancelKey: backKey,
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

/// 「メニュー画像を追加」の枠。押すと「準備中です」と出し、何も保存しない。
///
/// デザイン案: docs/2-basic-design/design/AdminMenuEdit.dc.html の
/// `height:180px;border-radius:16px;border:2px dashed line;`
/// `background:surface;color:pd`
class _ImageUploadBox extends StatelessWidget {
  const _ImageUploadBox();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const radius = BorderRadius.all(
      Radius.circular(AppSizes.imageUploadRadius),
    );
    return CustomPaint(
      foregroundPainter: const _DashedBorderPainter(radius: radius),
      child: Material(
        color: AppColors.surface,
        borderRadius: radius,
        child: InkWell(
          key: MenuEditKeys.imageUpload,
          borderRadius: radius,
          onTap: () => showAppSnackBar(
            context,
            l10n.placeholderMessage,
            kind: AppToastKind.info,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.imageUploadHeight,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSizes.imageUploadGap,
                children: [
                  const AppIcon(
                    AppIconGlyph.camera,
                    size: AppSizes.imageUploadIconSize,
                    color: AppColors.pd,
                  ),
                  Text(
                    l10n.menuImageAdd,
                    style: const TextStyle(
                      fontSize: AppSizes.imageUploadLabelFontSize,
                      fontWeight: FontWeight.w700,
                      color: AppColors.pd,
                    ),
                  ),
                  Text(
                    l10n.menuImageRecommendedSize,
                    style: const TextStyle(
                      fontSize: AppSizes.imageUploadNoteFontSize,
                      color: AppColors.sub,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 角丸の四角の破線（`border:2px dashed line`）を描く。
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.radius});

  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    const width = AppSizes.imageUploadBorderWidth;
    final outline = Path()
      ..addRRect(
        radius.toRRect(Offset.zero & size).deflate(width / 2),
      );
    final dashes = Path();
    for (final metric in outline.computeMetrics()) {
      for (
        var distance = 0.0;
        distance < metric.length;
        distance += AppSizes.imageUploadDash * 2
      ) {
        dashes.addPath(
          metric.extractPath(distance, distance + AppSizes.imageUploadDash),
          Offset.zero,
        );
      }
    }
    canvas.drawPath(
      dashes,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = AppColors.line,
    );
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.radius != radius;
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
