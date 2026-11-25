import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/widgets/app_labeled_text_field.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// パスワードの入力欄。右のボタンで、入力した文字を見せるか隠すかを切り替える。
///
/// デザイン案: docs/design/Login.dc.html・SignUp.dc.html のパスワードの入力欄
/// （右に 44×44 の「パスワードを表示」のボタン、目のアイコン 22px・線の太さ 1.8・sub の色）
class PasswordField extends StatefulWidget {
  const PasswordField({
    required this.fieldKey,
    required this.visibilityKey,
    required this.controller,
    required this.autofillHints,
    this.isRequired = false,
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
      obscureText: !_visible,
      autofillHints: widget.autofillHints,
      textInputAction: widget.textInputAction,
      onFieldSubmitted: widget.onFieldSubmitted,
      errorText: widget.errorText,
      suffixIcon: IconButton(
        key: widget.visibilityKey,
        onPressed: () => setState(() => _visible = !_visible),
        tooltip: _visible ? l10n.hidePassword : l10n.showPassword,
        icon: CustomPaint(
          key: PasswordFieldKeys.eyeIcon,
          size: const Size.square(AppSizes.inputIconSize),
          painter: EyeIconPainter(slashed: _visible),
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

/// 目のアイコン。デザイン案の SVG（`viewBox="0 0 24 24"`、`stroke-width="1.8"`、
/// 線の端と角は丸く）と同じ線で描く。Material の目のアイコンは塗りの字形で、
/// 線が太く見えるため使わない。
///
/// [slashed] のときは、隠すためのボタンとして、同じ線で斜めの線を足す
/// （デザイン案には描かれていない状態なので、同じ線の太さと色で作る）。
class EyeIconPainter extends CustomPainter {
  const EyeIconPainter({required this.slashed});

  final bool slashed;

  /// デザイン案の SVG の枠の大きさ。
  static const double _viewBox = 24;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _viewBox, size.height / _viewBox);
    final paint = Paint()
      ..color = AppColors.sub
      ..style = PaintingStyle.stroke
      ..strokeWidth = AppSizes.inputIconStrokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z
    final eye = Path()
      ..moveTo(2, 12)
      ..cubicTo(2, 12, 5.5, 5, 12, 5)
      ..cubicTo(18.5, 5, 22, 12, 22, 12)
      ..cubicTo(22, 12, 18.5, 19, 12, 19)
      ..cubicTo(5.5, 19, 2, 12, 2, 12)
      ..close();
    canvas
      ..drawPath(eye, paint)
      // <circle cx="12" cy="12" r="3"/>
      ..drawCircle(const Offset(12, 12), 3, paint);
    if (slashed) {
      canvas.drawLine(const Offset(3, 3), const Offset(21, 21), paint);
    }
  }

  @override
  bool shouldRepaint(EyeIconPainter oldDelegate) =>
      oldDelegate.slashed != slashed;
}
