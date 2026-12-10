import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_buttons.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';

/// 確認のダイアログ（[AppDialog]）を出す（要件 31）。
///
/// 上のボタン（[AppDialog.confirmLabel]）なら `true`、下のボタンやダイアログの外を
/// 押して閉じたとき、端末の戻るで閉じたときは `false` を返す。
///
/// [barrierDismissible] が `false` なら、ダイアログの外を押しても閉じない
/// （ログインの有効期限切れ D-11）。
Future<bool> showAppDialog(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierColor: AppColors.scrim,
      barrierDismissible: barrierDismissible,
      builder: builder,
    ) ??
    false;

/// ダイアログの種類。
enum AppDialogTone {
  /// ふつうの操作。主ボタンはメインの色、アイコンの丸は soft の地と pd のアイコン。
  normal,

  /// 危険な操作（キャンセル・削除・予約にかかる保存）。主ボタンは danger の地、
  /// アイコンの丸は dangerSoft の地と danger のアイコン。
  danger,

  /// 注意の知らせ（予約の重複 D-05）。主ボタンはメインの色、アイコンの丸は
  /// dangerSoft の地と danger のアイコン。
  caution,

  /// 編集内容の破棄（D-09）。アイコンの丸は accentSoft の地と accent のアイコン。
  /// ボタンの並びがほかと逆で、上が枠線のボタン（[AppDialog.confirmLabel]。「保存せずに
  /// 戻る」）、下がメインの色の主ボタン（[AppDialog.cancelLabel]。「編集を続ける」）。
  /// 目立たせるのは、入力を残すほうにする。
  discard,

  /// 保存していない変更の確認（A-07）。アイコンの丸は [discard] と同じ accentSoft の地と
  /// accent のアイコン。ボタンは、ふつうの並び（上が主ボタン）で、[AppDialog.buttons] で渡す。
  unsaved,
}

/// ダイアログの内容の箱の 1 行（項目名と値）。
typedef AppDialogDetail = ({String label, String value});

/// 共通の確認のダイアログ（要件 31、技術的な決定 10）。
///
/// 上から、アイコンの丸（[icon] があるとき）・題名・本文（[message] があるとき）・
/// 内容の箱（[details] があるとき）・一言（[note] があるとき）・ボタン 2 つ（上が
/// 主ボタン、下が枠線のボタン。
/// [cancelLabel] が `null` なら主ボタンだけ）を
/// 中央にそろえて縦に並べる。文字の大きさを上げたときや縦の短い画面では、中が縦に
/// 動き、ボタンまで届く。
///
/// 上のボタンは `true`、下のボタンは `false` で閉じる。出すときは [showAppDialog] を使う。
/// ボタンが 3 つあるときは [AppDialog.withButtons] でボタンを渡す（A-07）。
///
/// デザイン案: docs/2-basic-design/design/DialogsUser.dc.html（D-01・D-07）、
/// docs/2-basic-design/design/DialogsAdmin.dc.html（A-01・A-04・A-06・A-07）
/// （`width:300px;padding:24px 20px 18px;border-radius:20px;gap:14px`）。
/// 幅だけはデザイン案と違い、画面の幅から左右 16 を引いた幅にする（#237）。
class AppDialog extends StatelessWidget {
  const AppDialog({
    required this.title,
    required this.confirmLabel,
    this.cancelLabel,
    this.tone = AppDialogTone.normal,
    this.icon,
    this.message,
    this.details = const [],
    this.note,
    this.confirmGlyph,
    this.confirmKey,
    this.cancelKey,
    super.key,
  }) : buttons = null;

  /// ボタンを [buttons] で渡すダイアログ（ボタンが 3 つある A-07 など）。閉じるのと、
  /// 閉じたときの値は、渡すボタンが受け持つ。[showAppDialog] ではなく、値を決めた
  /// `showDialog` で出す。
  const AppDialog.withButtons({
    required this.title,
    required List<Widget> this.buttons,
    this.tone = AppDialogTone.normal,
    this.icon,
    this.message,
    super.key,
  }) : confirmLabel = '',
       cancelLabel = null,
       details = const [],
       note = null,
       confirmGlyph = null,
       confirmKey = null,
       cancelKey = null;

  final AppDialogTone tone;

  /// アイコンの丸の中のアイコン。`null` ならアイコンの丸を置かない（A-06）。
  final AppIconGlyph? icon;

  final String title;

  /// 題名の下の本文。`null` なら置かない。
  final String? message;

  /// 内容の箱の行。空なら内容の箱を置かない。
  final List<AppDialogDetail> details;

  /// 内容の箱の下の小さな一言（sub の 12）。`null` なら置かない（当日の電話の
  /// ダイアログ）。
  final String? note;

  /// 上の主ボタンの、文字の前のアイコン。`null` なら置かない。
  final AppIconGlyph? confirmGlyph;

  /// 上の主ボタンの文字。
  final String confirmLabel;

  /// 下の枠線のボタンの文字（「戻る」「キャンセル」）。`null` なら下のボタンを置かない
  /// （D-05・D-11）。
  final String? cancelLabel;

  /// 上の主ボタンの Key。
  final Key? confirmKey;

  /// 下の枠線のボタンの Key。
  final Key? cancelKey;

  /// [AppDialog.withButtons] で渡したボタン（上から並べる）。`null` なら、
  /// [confirmLabel]・[cancelLabel] のボタンを置く。
  final List<Widget>? buttons;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    final message = this.message;
    final note = this.note;
    final cancelLabel = this.cancelLabel;
    final buttons = this.buttons;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: AppSizes.dialogInsetPadding,
      // 幅は、外の空き（左右 16）を除いた画面の幅いっぱいにする（#237）。
      child: SizedBox(
        width: double.infinity,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.all(
              Radius.circular(AppSizes.dialogRadius),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.dialogShadow,
                blurRadius: AppSizes.dialogShadowBlur,
                offset: Offset(0, AppSizes.dialogShadowOffsetY),
              ),
            ],
          ),
          // 画面の名前は、題名の Text が持つ（Material の AlertDialog と同じ形）。
          // ここで label を付けると、題名が 2 回読まれる。
          child: Semantics(
            scopesRoute: true,
            explicitChildNodes: true,
            child: SingleChildScrollView(
              padding: AppSizes.dialogPadding,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSizes.dialogGap,
                children: [
                  if (icon != null)
                    Center(
                      child: _IconCircle(icon: icon, tone: tone),
                    ),
                  Semantics(
                    namesRoute: true,
                    container: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: AppFonts.heading,
                        fontFamilyFallback: AppFonts.headingFallback,
                        fontSize: AppSizes.dialogTitleFontSize,
                        fontWeight: FontWeight.w700,
                        height: AppSizes.dialogTitleLineHeight,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  if (message != null)
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: AppSizes.dialogMessageFontSize,
                        height: AppSizes.dialogMessageLineHeight,
                        color: AppColors.sub,
                      ),
                    ),
                  if (details.isNotEmpty) _Details(details: details),
                  if (note != null)
                    Text(
                      note,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: AppSizes.dialogNoteFontSize,
                        height: AppSizes.dialogNoteLineHeight,
                        color: AppColors.sub,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(
                      top: AppSizes.dialogButtonsTopMargin,
                    ),
                    child: Column(
                      spacing: AppSizes.dialogButtonGap,
                      children: [
                        if (buttons != null)
                          ...buttons
                        else if (tone == AppDialogTone.discard) ...[
                          AppOutlinedButton(
                            key: confirmKey,
                            label: confirmLabel,
                            tone: AppOutlinedButtonTone.neutral,
                            onPressed: () => Navigator.of(context).pop(true),
                          ),
                          if (cancelLabel != null)
                            AppPrimaryButton(
                              key: cancelKey,
                              label: cancelLabel,
                              onPressed: () => Navigator.of(context).pop(false),
                            ),
                        ] else ...[
                          AppPrimaryButton(
                            key: confirmKey,
                            label: confirmLabel,
                            glyph: confirmGlyph,
                            backgroundColor: tone == AppDialogTone.danger
                                ? AppColors.danger
                                : null,
                            onPressed: () => Navigator.of(context).pop(true),
                          ),
                          if (cancelLabel != null)
                            AppOutlinedButton(
                              key: cancelKey,
                              label: cancelLabel,
                              tone: AppOutlinedButtonTone.neutral,
                              onPressed: () => Navigator.of(context).pop(false),
                            ),
                        ],
                      ],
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

/// アイコンの丸（`56×56;border-radius:28px`）。
class _IconCircle extends StatelessWidget {
  const _IconCircle({required this.icon, required this.tone});

  final AppIconGlyph icon;
  final AppDialogTone tone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      AppDialogTone.normal => (AppColors.soft, AppColors.pd),
      AppDialogTone.danger ||
      AppDialogTone.caution => (AppColors.dangerSoft, AppColors.danger),
      AppDialogTone.discard ||
      AppDialogTone.unsaved => (AppColors.accentSoft, AppColors.accent),
    };
    return Container(
      width: AppSizes.dialogIconCircleSize,
      height: AppSizes.dialogIconCircleSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        shape: BoxShape.circle,
      ),
      child: AppIcon(
        icon,
        size: AppSizes.dialogIconSize,
        color: foreground,
      ),
    );
  }
}

/// 内容の箱（bg の地・角丸 12。項目名は sub、値は ink の 700 で右にそろえる）。
class _Details extends StatelessWidget {
  const _Details({required this.details});

  final List<AppDialogDetail> details;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontFamily: AppFonts.body,
      fontSize: AppSizes.dialogDetailsFontSize,
    );
    return Container(
      padding: AppSizes.dialogDetailsPadding,
      decoration: const BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.all(
          Radius.circular(AppSizes.dialogDetailsRadius),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSizes.dialogDetailsRowGap,
        children: [
          for (final detail in details)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSizes.dialogDetailsColumnGap,
              children: [
                Text(
                  detail.label,
                  style: style.copyWith(color: AppColors.sub),
                ),
                Expanded(
                  child: Text(
                    detail.value,
                    textAlign: TextAlign.right,
                    style: style.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
