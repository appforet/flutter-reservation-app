import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';

/// お店のロゴ（ななかまどの葉と実）。飾りなので、読み上げでは読まない。
///
/// デザイン案: docs/2-basic-design/design/Welcome.dc.html のロゴの SVG（`viewBox="0 0 64 64"`。
/// 茎は primary の線、葉は primary の楕円、実は accent の円）を、そのまま写したもの。
/// ホームの上部（docs/2-basic-design/design/Home.dc.html の `svg viewBox="0 0 64 64"`）も同じ絵。
class AppLogo extends StatelessWidget {
  const AppLogo({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: const CustomPaint(painter: _LogoPainter()),
    ),
  );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  /// デザイン案の SVG の `viewBox` の一辺。
  static const double _viewBox = 64;

  /// 葉（`<ellipse cx cy rx ry transform="rotate(角度 cx cy)">`）。
  static const List<
    ({double cx, double cy, double rx, double ry, double degrees})
  >
  _leaves = [
    (cx: 32.0, cy: 11.0, rx: 4.0, ry: 8.5, degrees: 0.0),
    (cx: 24.5, cy: 21.0, rx: 3.8, ry: 8.5, degrees: -52.0),
    (cx: 39.5, cy: 21.0, rx: 3.8, ry: 8.5, degrees: 52.0),
    (cx: 23.5, cy: 32.0, rx: 3.8, ry: 8.5, degrees: -58.0),
    (cx: 40.5, cy: 32.0, rx: 3.8, ry: 8.5, degrees: 58.0),
  ];

  /// 実（`<circle cx cy r>`）。
  static const List<({double cx, double cy, double r})> _berries = [
    (cx: 43.0, cy: 48.0, r: 5.0),
    (cx: 50.5, cy: 43.5, r: 4.4),
    (cx: 50.0, cy: 52.5, r: 4.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // 茎（`M31 58 C31 46 32 30 32 13`、stroke-width 2.6、端は丸い）。
    canvas
      ..scale(size.shortestSide / _viewBox)
      ..drawPath(
        Path()
          ..moveTo(31, 58)
          ..cubicTo(31, 46, 32, 30, 32, 13),
        Paint()
          ..color = AppColors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    final leafPaint = Paint()..color = AppColors.primary;
    for (final leaf in _leaves) {
      canvas
        ..save()
        ..translate(leaf.cx, leaf.cy)
        ..rotate(leaf.degrees * math.pi / 180)
        ..drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: leaf.rx * 2,
            height: leaf.ry * 2,
          ),
          leafPaint,
        )
        ..restore();
    }
    final berryPaint = Paint()..color = AppColors.accent;
    for (final berry in _berries) {
      canvas.drawCircle(Offset(berry.cx, berry.cy), berry.r, berryPaint);
    }
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) => false;
}
