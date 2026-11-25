import 'package:flutter/material.dart';

/// デザイン案の線のアイコンの形。
enum AppLineIconShape {
  /// 人（マイページのお名前のカード・下のタブの「マイページ」）。
  ///
  /// デザイン案: `<circle cx="12" cy="8" r="4"/>`
  /// `<path d="M4 21c0-4 3.6-7 8-7s8 3 8 7"/>`
  person,
}

/// デザイン案（`docs/design/`）の線のアイコン。Material のアイコンとは形が違うので、
/// デザイン案の SVG（24×24 の枠、`stroke-width:1.8`、線の端と角は丸）を、そのまま描く。
///
/// デザイン案: docs/design/MyPage.dc.html のお名前のカードなど
class AppLineIcon extends StatelessWidget {
  const AppLineIcon(
    this.shape, {
    required this.size,
    required this.color,
    super.key,
  });

  final AppLineIconShape shape;

  /// アイコンの幅と高さ。
  final double size;

  final Color color;

  /// デザイン案の SVG の枠の大きさ（`viewBox="0 0 24 24"`）。
  static const double viewBoxSize = 24;

  /// デザイン案の線の太さ（枠 24 に対して）。
  static const double strokeWidth = 1.8;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _LineIconPainter(shape, color)),
    ),
  );
}

class _LineIconPainter extends CustomPainter {
  const _LineIconPainter(this.shape, this.color);

  final AppLineIconShape shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / AppLineIcon.viewBoxSize;
    canvas.scale(scale);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = AppLineIcon.strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (shape) {
      case AppLineIconShape.person:
        canvas
          ..drawCircle(const Offset(12, 8), 4, paint)
          // M4 21 c0-4 3.6-7 8-7 s8 3 8 7（s の最初の制御点は、前の制御点の折り返し）
          ..drawPath(
            Path()
              ..moveTo(4, 21)
              ..cubicTo(4, 17, 7.6, 14, 12, 14)
              ..cubicTo(16.4, 14, 20, 17, 20, 21),
            paint,
          );
    }
  }

  @override
  bool shouldRepaint(_LineIconPainter oldDelegate) =>
      oldDelegate.shape != shape || oldDelegate.color != color;
}
