import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';

/// ゴミ箱のアイコン（削除のボタン）。デザイン案の線の絵をそのまま描く。
///
/// Material のアイコン（`Icons.delete_outline`）とは形が違うので、デザイン案の
/// SVG（`viewBox="0 0 24 24"`、`stroke-width="1.8"`、線の端と角は丸）を描き写す。
/// 色は、まわりの `IconTheme`（`IconButton` の `color` など）か [color] を使う。
///
/// デザイン案: docs/design/AdminSchedule.dc.html の臨時休業の行の削除
/// （`<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/>`）
class AppTrashIcon extends StatelessWidget {
  const AppTrashIcon({this.size, this.color, this.semanticLabel, super.key});

  /// 大きさ。`null` なら `IconTheme` の大きさ。
  final double? size;

  /// 線の色。`null` なら `IconTheme` の色。
  final Color? color;

  /// 読み上げの名前。
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final size = this.size ?? iconTheme.size ?? AppSizes.buttonIconSize;
    final icon = SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _TrashPainter(color ?? iconTheme.color ?? Colors.black),
      ),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: icon);
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(child: icon),
    );
  }
}

class _TrashPainter extends CustomPainter {
  _TrashPainter(this.color);

  final Color color;

  /// デザイン案の SVG の枠の大きさと線の太さ。
  static const double _viewBox = 24;
  static const double _strokeWidth = 1.8;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / _viewBox;
    canvas.scale(scale);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      // M4 7h16（ふた）
      ..moveTo(4, 7)
      ..lineTo(20, 7)
      // M9 7V4h6v3（取っ手）
      ..moveTo(9, 7)
      ..lineTo(9, 4)
      ..lineTo(15, 4)
      ..lineTo(15, 7)
      // M6 7l1 13h10l1-13（本体）
      ..moveTo(6, 7)
      ..lineTo(7, 20)
      ..lineTo(17, 20)
      ..lineTo(18, 7);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_TrashPainter oldDelegate) => oldDelegate.color != color;
}
