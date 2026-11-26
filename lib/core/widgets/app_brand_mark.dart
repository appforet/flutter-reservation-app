import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';

/// お店の印（ななかまどの葉と実）。飾りなので、読み上げでは読まない
/// （店名は、並べて置く文字で読む）。
///
/// デザイン案: docs/design/Home.dc.html の上部の `svg viewBox="0 0 64 64"`
/// （葉は primary、実は accent）
class AppBrandMark extends StatelessWidget {
  const AppBrandMark({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: const _BrandMarkPainter(),
    ),
  );
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter();

  /// デザイン案の SVG の座標の大きさ。
  static const double _viewBox = 64;

  /// 葉（中心・横の半径・縦の半径・傾き（度））。
  static const List<
    ({double cx, double cy, double rx, double ry, double rotate})
  >
  _leaves = [
    (cx: 32.0, cy: 11.0, rx: 4.0, ry: 8.5, rotate: 0.0),
    (cx: 24.5, cy: 21.0, rx: 3.8, ry: 8.5, rotate: -52.0),
    (cx: 39.5, cy: 21.0, rx: 3.8, ry: 8.5, rotate: 52.0),
    (cx: 23.5, cy: 32.0, rx: 3.8, ry: 8.5, rotate: -58.0),
    (cx: 40.5, cy: 32.0, rx: 3.8, ry: 8.5, rotate: 58.0),
  ];

  /// 実（中心・半径）。
  static const List<({double cx, double cy, double r})> _berries = [
    (cx: 43.0, cy: 48.0, r: 5.0),
    (cx: 50.5, cy: 43.5, r: 4.4),
    (cx: 50.0, cy: 52.5, r: 4.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // 茎（`M31 58 C31 46 32 30 32 13`、太さ 2.6、端は丸）。
    canvas
      ..scale(size.width / _viewBox, size.height / _viewBox)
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
    final leaf = Paint()..color = AppColors.primary;
    for (final l in _leaves) {
      canvas
        ..save()
        ..translate(l.cx, l.cy)
        ..rotate(l.rotate * math.pi / 180)
        ..drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: l.rx * 2,
            height: l.ry * 2,
          ),
          leaf,
        )
        ..restore();
    }
    final berry = Paint()..color = AppColors.accent;
    for (final b in _berries) {
      canvas.drawCircle(Offset(b.cx, b.cy), b.r, berry);
    }
  }

  @override
  bool shouldRepaint(_BrandMarkPainter oldDelegate) => false;
}
