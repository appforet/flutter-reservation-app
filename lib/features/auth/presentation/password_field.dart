import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_labeled_text_field.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// パスワードの入力欄。右のボタンで、入力した文字を見せるか隠すかを切り替える。
///
/// デザイン案: docs/2-basic-design/design/Login.dc.html・SignUp.dc.html のパスワードの入力欄
/// （右に 44×44 の「パスワードを表示」のボタン、目のアイコン 22px・線の太さ 1.8・sub の色）
class PasswordField extends StatefulWidget {
  const PasswordField({
    required this.fieldKey,
    required this.visibilityKey,
    required this.controller,
    required this.autofillHints,
    this.isRequired = false,
    this.hintText,
    this.textInputAction,
    this.onFieldSubmitted,
    this.errorText,
    super.key,
  });

  /// 入力欄（`TextFormField`）の Key。
  final Key fieldKey;

  /// 表示の切り替えのボタンの Key。
  final Key visibilityKey;

  final TextEditingController controller;
  final Iterable<String> autofillHints;
  final bool isRequired;

  /// 入力欄の中の例（placeholder）。
  final String? hintText;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;

  /// 入力欄の下のエラーの文。
  final String? errorText;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  var _visible = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppLabeledTextField(
      label: l10n.passwordLabel,
      fieldKey: widget.fieldKey,
      controller: widget.controller,
      isRequired: widget.isRequired,
      hintText: widget.hintText,
      obscureText: !_visible,
      autofillHints: widget.autofillHints,
      textInputAction: widget.textInputAction,
      onFieldSubmitted: widget.onFieldSubmitted,
      errorText: widget.errorText,
      suffixIcon: IconButton(
        key: widget.visibilityKey,
        onPressed: () => setState(() => _visible = !_visible),
        tooltip: _visible ? l10n.hidePassword : l10n.showPassword,
        // Material の目のアイコンは塗りの字形で線が太く見えるので、デザイン案と
        // 同じ線のアイコンにする。見せている間は斜めの線を足す。
        icon: AppIcon(
          _visible ? AppIconGlyph.eyeOff : AppIconGlyph.eye,
          key: PasswordFieldKeys.eyeIcon,
          size: AppSizes.inputIconSize,
          color: AppColors.sub,
        ),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppSizes.tapTarget),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
  }
}

/// [PasswordField] の部品の Key（テストで使う）。
abstract final class PasswordFieldKeys {
  static const eyeIcon = Key('passwordField.eyeIcon');
}
