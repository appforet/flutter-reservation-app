import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_fonts.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// ラベル付きの入力欄（要件 7）。上にラベル（必須の印）、下に補足の文を置く。
///
/// 入力欄の高さ 52 は最小の値で、文字の大きさを上げると入力欄が伸びる。
/// 読み上げでは、ラベル（と「必須」）を入力欄の名前として読む。
///
/// デザイン案: docs/design/SignUp.dc.html・Login.dc.html の入力欄
/// （`height:52px;padding:0 14px;border:1px solid line;border-radius:12px;`
/// `font-size:16px`）
class AppLabeledTextField extends StatelessWidget {
  const AppLabeledTextField({
    required this.label,
    this.fieldKey,
    this.controller,
    this.focusNode,
    this.isRequired = false,
    this.hintText,
    this.helperText,
    this.errorText,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.autofillHints,
    this.inputFormatters,
    this.suffixIcon,
    this.enabled,
    this.readOnly = false,
    this.onTap,
    this.minLines,
    this.maxLines = 1,
    this.onChanged,
    this.onFieldSubmitted,
    this.validator,
    super.key,
  });

  /// 入力欄の名前。
  final String label;

  /// 入力欄（`TextFormField`）の Key。
  final Key? fieldKey;

  final TextEditingController? controller;

  /// 入力欄のフォーカス（エラーのとき、最初の欄にフォーカスを移すのに使う）。
  final FocusNode? focusNode;

  /// ラベルの横に「必須」の印を出すか。
  final bool isRequired;

  /// 入力欄の中の例（placeholder）。
  final String? hintText;

  /// 入力欄の下の補足の文。
  final String? helperText;

  /// 入力欄の下のエラーの文。
  final String? errorText;

  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;

  /// 入力欄の右に置く部品（パスワードの表示の切り替えなど。44×44 以上にする）。
  final Widget? suffixIcon;

  final bool? enabled;

  /// 文字を直せないようにするか（メールアドレスの表示・カレンダーで選ぶ生年月日）。
  final bool readOnly;

  /// 入力欄を押したとき（カレンダーを開くなど）。
  final GestureTapCallback? onTap;

  /// 複数行の入力欄の、最初から取っておく行数。
  final int? minLines;

  /// 行数の上限。`null` なら、入力に合わせて伸びる（複数行の入力欄）。
  final int? maxLines;

  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final helper = helperText;
    // キーボードが出ると、入力欄はカーソルが見えるところまで動かす。そのときに上の
    // ラベル（と必須の印）が上部バーに隠れないよう、ラベルの行と入力欄との間隔の分も
    // 上に余白を取る（PR #142 のレビュー）。
    final scaler = MediaQuery.textScalerOf(context);
    final labelRowHeight =
        math.max(
              scaler.scale(AppSizes.fieldLabelFontSize),
              scaler.scale(AppSizes.requiredMarkFontSize),
            ) *
            _labelLineHeight +
        AppSizes.requiredMarkPadding.vertical;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.fieldGap,
      children: [
        // ラベルは入力欄の名前として読むので、ここは読み上げない。
        ExcludeSemantics(
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: AppSizes.fieldLabelFontSize,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              if (isRequired) const _RequiredMark(),
            ],
          ),
        ),
        Semantics(
          label: isRequired ? '$label ${l10n.requiredMark}' : label,
          child: TextFormField(
            key: fieldKey,
            controller: controller,
            focusNode: focusNode,
            scrollPadding: EdgeInsets.fromLTRB(
              _scrollMargin,
              _scrollMargin + labelRowHeight + AppSizes.fieldGap,
              _scrollMargin,
              _scrollMargin,
            ),
            readOnly: readOnly,
            onTap: onTap,
            minLines: minLines,
            maxLines: maxLines,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            obscureText: obscureText,
            autofillHints: autofillHints,
            inputFormatters: inputFormatters,
            enabled: enabled,
            onChanged: onChanged,
            onFieldSubmitted: onFieldSubmitted,
            validator: validator,
            style: const TextStyle(
              fontFamily: AppFonts.body,
              fontSize: AppSizes.inputFontSize,
              color: AppColors.ink,
            ),
            decoration: InputDecoration(
              hintText: hintText,
              errorText: errorText,
              errorMaxLines: 3,
              suffixIcon: suffixIcon,
              filled: true,
              fillColor: AppColors.surface,
              constraints: const BoxConstraints(
                minHeight: AppSizes.inputHeight,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSizes.inputHorizontalPadding,
                vertical: 14,
              ),
            ),
          ),
        ),
        if (helper != null)
          Text(
            helper,
            style: const TextStyle(
              fontSize: AppSizes.helperFontSize,
              color: AppColors.sub,
            ),
          ),
      ],
    );
  }
}

/// ラベルの文字の行の高さの、文字の大きさに対する割合（日本語の字形の行の高さより
/// 少し大きく取る）。
const double _labelLineHeight = 1.5;

/// 入力欄をカーソルが見えるところまで動かすときの、まわりの余白（`TextField` の既定と同じ）。
const double _scrollMargin = 20;

/// ラベルの横の「必須」の印。
class _RequiredMark extends StatelessWidget {
  const _RequiredMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: AppLabeledTextFieldKeys.requiredMark,
      padding: AppSizes.requiredMarkPadding,
      decoration: const BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.all(
          Radius.circular(AppSizes.requiredMarkRadius),
        ),
      ),
      child: Text(
        AppLocalizations.of(context).requiredMark,
        style: const TextStyle(
          fontSize: AppSizes.requiredMarkFontSize,
          fontWeight: FontWeight.w700,
          color: AppColors.accentText,
        ),
      ),
    );
  }
}

/// [AppLabeledTextField] の部品の Key（テストで使う）。
abstract final class AppLabeledTextFieldKeys {
  static const requiredMark = Key('appLabeledTextField.requiredMark');
}
