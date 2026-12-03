import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 選択肢のボトムシートの Key（文言の変更で壊れないもの）。
abstract final class AppOptionSheetKeys {
  static const sheet = Key('appOptionSheet');
  static const handle = Key('appOptionSheet.handle');
  static const cancel = Key('appOptionSheet.cancel');

  /// 選んでいる行のチェックの印。
  static const check = Key('appOptionSheet.check');
}

/// ボトムシートの選択肢 1 つ（値・行の文言・行の Key）。
typedef AppOptionSheetItem<T> = ({T value, String label, Key? key});

/// 選択肢のボトムシート（[AppOptionSheet]）を開く（#112 要件 3、技術的な決定 7）。
///
/// 選択肢の行を押すと、その値を `(value: …)` にして返す。「キャンセル」・シートの外・
/// 端末の戻るで閉じたときは `null` を返す（値が `null` の選択肢と見分けるため、
/// 値はレコードに包む）。保存は呼び出し元が行う。
Future<({T value})?> showAppOptionSheet<T>(
  BuildContext context, {
  required String title,
  required List<AppOptionSheetItem<T>> options,
  required T selected,
}) => showModalBottomSheet<({T value})>(
  context: context,
  // 下のタブの中の画面から開いても、デザイン案のとおり画面全体（下のタブも）を覆う。
  useRootNavigator: true,
  barrierColor: AppColors.scrim,
  backgroundColor: AppColors.surface,
  // 文字を大きくしたときに、画面の高さを超えてもシートの中で動かせるようにする。
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: false,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(
      top: Radius.circular(AppSizes.sheetRadius),
    ),
  ),
  builder: (context) => AppOptionSheet<T>(
    title: title,
    options: options,
    selected: selected,
    onSelected: (value) => Navigator.of(context).pop((value: value)),
    onCancel: () => Navigator.of(context).pop(),
  ),
);

/// 選択肢のボトムシートの中身。
///
/// 上から、つまみ・題名・選択肢の行（line で区切る。選んでいる行には primary の
/// チェックの印）・「キャンセル」（枠線のボタン）を並べる。文字を大きくしたときは、
/// 中が縦に動き、「キャンセル」まで届く。
///
/// デザイン案: docs/2-basic-design/design/SheetsToasts.dc.html の S-01
class AppOptionSheet<T> extends StatelessWidget {
  const AppOptionSheet({
    required this.title,
    required this.options,
    required this.selected,
    required this.onSelected,
    required this.onCancel,
    super.key,
  });

  final String title;
  final List<AppOptionSheetItem<T>> options;

  /// いま選んでいる値。
  final T selected;

  final ValueChanged<T> onSelected;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
      key: AppOptionSheetKeys.sheet,
      padding: AppSizes.sheetPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSizes.sheetGap,
        children: [
          Center(
            child: Container(
              key: AppOptionSheetKeys.handle,
              width: AppSizes.sheetHandleWidth,
              height: AppSizes.sheetHandleHeight,
              decoration: const BoxDecoration(
                color: AppColors.line,
                borderRadius: BorderRadius.all(
                  Radius.circular(AppSizes.sheetHandleRadius),
                ),
              ),
            ),
          ),
          Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppFonts.heading,
                fontFamilyFallback: AppFonts.headingFallback,
                fontSize: AppSizes.sheetTitleFontSize,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, option) in options.indexed) ...[
                if (index > 0)
                  const Divider(
                    height: AppSizes.dividerThickness,
                    thickness: AppSizes.dividerThickness,
                    color: AppColors.line,
                  ),
                _OptionRow(
                  key: option.key,
                  label: option.label,
                  selected: option.value == selected,
                  onTap: () => onSelected(option.value),
                ),
              ],
            ],
          ),
          OutlinedButton(
            key: AppOptionSheetKeys.cancel,
            onPressed: onCancel,
            style: OutlinedButton.styleFrom(
              backgroundColor: AppColors.surface,
              foregroundColor: AppColors.ink,
              minimumSize: const Size.fromHeight(AppSizes.sheetCancelHeight),
              side: const BorderSide(color: AppColors.line),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(
                  Radius.circular(AppSizes.sheetCancelRadius),
                ),
              ),
              textStyle: const TextStyle(
                fontFamily: AppFonts.body,
                fontSize: AppSizes.sheetCancelFontSize,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(l10n.optionSheetCancel, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

/// 選択肢の行。選んでいる行は、右に primary のチェックの印を出し、読み上げでは
/// 「選択中」として読む。
class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      enabled: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSizes.sheetOptionMinHeight,
          ),
          child: Padding(
            padding: AppSizes.sheetOptionPadding,
            child: Row(
              spacing: AppSizes.sheetOptionGap,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: AppSizes.sheetOptionFontSize,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                if (selected)
                  const AppIcon(
                    AppIconGlyph.check,
                    key: AppOptionSheetKeys.check,
                    size: AppSizes.sheetCheckIconSize,
                    color: AppColors.primary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
