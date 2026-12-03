import 'package:flutter/material.dart';
import 'package:reservation_app/core/theme/app_colors.dart';

/// デザイン案のアイコンの種類。
///
/// デザイン案（`docs/2-basic-design/design/*.dc.html`）の inline SVG（`viewBox="0 0 24 24"`、
/// 線だけで描き、線の端と角は丸い）を、そのまま [Path] に写したもの。Material の
/// アイコンで代わりにしない。
///
/// デザイン案にない形（[eyeOff]・[minus] など）は、同じ線の決まりで足し、それぞれの
/// 説明にそう書く。
enum AppIconGlyph {
  /// 左向きの山形（戻る・前の週）。`M15 18l-6-6 6-6`
  chevronLeft,

  /// 右向きの山形（次の週）。`M9 18l6-6-6-6`
  chevronRight,

  /// チェック（済んだ手順・予約完了）。`M5 12.5l4.5 4.5L19 7`
  check,

  /// 箇条書き（メニュー）。`M9 6h11M9 12h11M9 18h11M4.5 6h.01M4.5 12h.01M4.5 18h.01`
  list,

  /// 画像（メニューの画像の置き場）。
  /// `<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/>`
  /// `<path d="M21 16l-5-5-9 9"/>`
  image,

  /// カレンダー（日時）。
  /// `<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/>`
  calendar,

  /// 円の記号（料金）。`M6 4l6 8 6-8M12 12v8M8 13h8M8 17h8`
  yen,

  /// 人（お名前・マイページのお名前のカード）。
  /// `<circle cx="12" cy="8" r="4"/><path d="M4 21c0-4 3.6-7 8-7s8 3 8 7"/>`
  person,

  /// 目（パスワードの入力欄の「パスワードを表示」）。docs/2-basic-design/design/Login.dc.html の
  /// `<path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>`
  eye,

  /// 斜めの線を足した目（パスワードを見せている間の「パスワードを隠す」）。
  /// デザイン案には描かれていない状態なので、[eye] に同じ線で斜めの線を足す。
  eyeOff,

  /// ゴミ箱（メニューの削除の確認。docs/2-basic-design/design/DialogsAdmin.dc.html の A-01。
  /// 臨時休業の行の削除。docs/2-basic-design/design/AdminSchedule.dc.html）。
  /// `M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13`
  trash,

  /// 扉から出る矢印（ログアウトの確認。docs/2-basic-design/design/DialogsUser.dc.html の D-07）。
  /// `M15 4h4v16h-4M10 8l-4 4 4 4M6 12h10`
  logout,

  /// ベル（お知らせ。「準備中です」の通知）。docs/2-basic-design/design/Home.dc.html のお知らせの
  /// `<path d="M6 16v-5a6 6 0 0 1 12 0v5l2 2H4z"/><path d="M10 21h4"/>`
  bell,

  /// 丸の中の「i」（注意。失敗の通知。docs/2-basic-design/design/SheetsToasts.dc.html の T-07）。
  /// `<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/>`
  info,

  /// 錠前（ログインの有効期限切れ。docs/2-basic-design/design/DialogsUser.dc.html の D-11）。
  /// `<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>`
  lock,

  /// 家（下のタブの「ホーム」）。docs/2-basic-design/design/Home.dc.html の `nav`
  /// `M3 10.5 12 3l9 7.5V20a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z`
  home,

  /// お店の建物（下のタブの「お店」「店舗」）。docs/2-basic-design/design/ShopInfo.dc.html の `nav`
  /// `M3 9l2-5h14l2 5M3 9h18M5 9v11h14V9M10 20v-6h4v6`
  shop,

  /// 時計（お店の営業時間）。docs/2-basic-design/design/ShopInfo.dc.html
  /// `<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>`
  clock,

  /// 電話（「電話する」・お店の電話番号）。docs/2-basic-design/design/ShopInfo.dc.html
  /// `M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2`
  /// `A16 16 0 0 1 3 6a2 2 0 0 1 2-2z`
  phone,

  /// 十字（「メニューを登録」）。docs/2-basic-design/design/AdminDashboard.dc.html の管理メニュー
  /// `M12 5v14M5 12h14`
  plus,

  /// 横線（予約枠の数の「減らす」）。`M5 12h14`
  ///
  /// デザイン案（docs/2-basic-design/design/AdminSchedule.dc.html）のステッパーは文字の「−」「＋」で、
  /// この形はデザイン案にない。[plus] とそろえるために、[plus] の横の線だけを描く。
  minus,

  /// ばつ（キャンセル受付期限・生年月日を空に戻す）。`M6 6l12 12M18 6 6 18`
  close,

  /// 鉛筆（編集内容の破棄。docs/2-basic-design/design/DialogsUser.dc.html の D-09）。
  /// `<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13.5 6.5l4 4"/>`
  pencil,

  /// カメラ（メニューの編集の画像の欄）。docs/2-basic-design/design/AdminMenuEdit.dc.html の
  /// `<path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>`
  camera,

  /// 地図のピン（住所・地図）。
  /// `<path d="M12 21s-7-6.2-7-11.5A7 7 0 0 1 19 9.5C19 14.8 12 21 12 21z"/>`
  /// `<circle cx="12" cy="9.5" r="2.5"/>`
  mapPin,

  /// 電車（アクセス）。
  /// `<rect x="5" y="3" width="14" height="14" rx="3"/>`
  /// `<path d="M5 10h14M8 21l2-4M16 21l-2-4"/>`
  train,

  /// 車（駐車場）。
  /// `<path d="M4 16v-3l2-5h12l2 5v3z"/>`
  /// `<circle cx="8" cy="17" r="1.6"/><circle cx="16" cy="17" r="1.6"/>`
  car,
}

/// デザイン案のアイコン（[AppIconGlyph]）を、線で描く部品。
///
/// 大きさと色は、渡さなければ [IconTheme] のもの（`IconButton` の中では、押せる・
/// 押せないに合わせた色）を使う。線の太さはデザイン案の `stroke-width`
/// （24 の枠に対する値、既定 1.8）で、大きさに合わせて太くなる。
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.glyph, {
    this.size,
    this.color,
    this.strokeWidth = defaultStrokeWidth,
    this.semanticLabel,
    super.key,
  });

  /// デザイン案のアイコンの既定の線の太さ（`stroke-width="1.8"`）。
  static const double defaultStrokeWidth = 1.8;

  final AppIconGlyph glyph;

  /// 大きさ。`null` なら [IconTheme] の大きさ。
  final double? size;

  /// 色。`null` なら [IconTheme] の色。
  final Color? color;

  /// 線の太さ（24 の枠に対する値）。
  final double strokeWidth;

  /// 読み上げ用の名前。`null` なら飾りとして読み上げない。
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final size = this.size ?? theme.size ?? 24;
    final color = this.color ?? theme.color ?? AppColors.ink;
    final icon = SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _GlyphPainter(
          glyph: glyph,
          color: color,
          strokeWidth: strokeWidth,
        ),
      ),
    );
    final label = semanticLabel;
    return label == null
        ? ExcludeSemantics(child: icon)
        : Semantics(label: label, child: icon);
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter({
    required this.glyph,
    required this.color,
    required this.strokeWidth,
  });

  final AppIconGlyph glyph;
  final Color color;
  final double strokeWidth;

  /// デザイン案の SVG の `viewBox` の一辺。
  static const double _viewBox = 24;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / _viewBox;
    canvas.scale(scale);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(pathOf(glyph), paint);
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// [glyph] の線（24×24 の枠の座標）。SVG のパスを 1 つずつ写す。
@visibleForTesting
Path pathOf(AppIconGlyph glyph) {
  final path = Path();
  void polyline(List<(double, double)> points) {
    path.moveTo(points.first.$1, points.first.$2);
    for (final (x, y) in points.skip(1)) {
      path.lineTo(x, y);
    }
  }

  // `h.01` の点（線の端が丸いので、短い線が点になる）。
  void dot(double x, double y) => polyline([(x, y), (x + 0.01, y)]);

  void roundedRect(double x, double y, double width, double height) =>
      path.addRRect(
        RRect.fromLTRBR(x, y, x + width, y + height, const Radius.circular(2)),
      );

  void circle(double cx, double cy, double r) =>
      path.addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));

  switch (glyph) {
    case AppIconGlyph.chevronLeft:
      polyline([(15, 18), (9, 12), (15, 6)]);
    case AppIconGlyph.chevronRight:
      polyline([(9, 18), (15, 12), (9, 6)]);
    case AppIconGlyph.check:
      polyline([(5, 12.5), (9.5, 17), (19, 7)]);
    case AppIconGlyph.list:
      for (final y in [6.0, 12.0, 18.0]) {
        polyline([(9, y), (20, y)]);
        dot(4.5, y);
      }
    case AppIconGlyph.image:
      roundedRect(3, 4, 18, 16);
      circle(9, 10, 2);
      polyline([(21, 16), (16, 11), (7, 20)]);
    case AppIconGlyph.calendar:
      roundedRect(3, 5, 18, 16);
      polyline([(3, 10), (21, 10)]);
      polyline([(8, 3), (8, 7)]);
      polyline([(16, 3), (16, 7)]);
    case AppIconGlyph.yen:
      polyline([(6, 4), (12, 12), (18, 4)]);
      polyline([(12, 12), (12, 20)]);
      polyline([(8, 13), (16, 13)]);
      polyline([(8, 17), (16, 17)]);
    case AppIconGlyph.person:
      circle(12, 8, 4);
      // `M4 21c0-4 3.6-7 8-7s8 3 8 7`（s の 1 つ目の制御点は、前の制御点の
      // 折り返し (16.4, 14)）。
      path
        ..moveTo(4, 21)
        ..cubicTo(4, 17, 7.6, 14, 12, 14)
        ..cubicTo(16.4, 14, 20, 17, 20, 21);
    case AppIconGlyph.eye || AppIconGlyph.eyeOff:
      // `M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z`（s の 1 つ目の制御点は、
      // 前の制御点の折り返し）
      path
        ..moveTo(2, 12)
        ..cubicTo(2, 12, 5.5, 5, 12, 5)
        ..cubicTo(18.5, 5, 22, 12, 22, 12)
        ..cubicTo(22, 12, 18.5, 19, 12, 19)
        ..cubicTo(5.5, 19, 2, 12, 2, 12)
        ..close();
      circle(12, 12, 3);
      if (glyph == AppIconGlyph.eyeOff) polyline([(3, 3), (21, 21)]);
    case AppIconGlyph.trash:
      polyline([(4, 7), (20, 7)]);
      polyline([(9, 7), (9, 4), (15, 4), (15, 7)]);
      polyline([(6, 7), (7, 20), (17, 20), (18, 7)]);
    case AppIconGlyph.logout:
      polyline([(15, 4), (19, 4), (19, 20), (15, 20)]);
      polyline([(10, 8), (6, 12), (10, 16)]);
      polyline([(6, 12), (16, 12)]);
    case AppIconGlyph.bell:
      // `a6 6 0 0 1 12 0`（半径 6 の弧で、上を回って右へ）。
      path
        ..moveTo(6, 16)
        ..lineTo(6, 11)
        ..arcToPoint(const Offset(18, 11), radius: const Radius.circular(6))
        ..lineTo(18, 16)
        ..lineTo(20, 18)
        ..lineTo(4, 18)
        ..close();
      polyline([(10, 21), (14, 21)]);
    case AppIconGlyph.info:
      circle(12, 12, 9);
      polyline([(12, 11), (12, 16)]);
      dot(12, 8);
    case AppIconGlyph.lock:
      roundedRect(5, 11, 14, 10);
      // `a4 4 0 0 1 8 0`（半径 4 の弧で、上を回って右へ）。
      path
        ..moveTo(8, 11)
        ..lineTo(8, 7)
        ..arcToPoint(const Offset(16, 7), radius: const Radius.circular(4))
        ..lineTo(16, 11);
    case AppIconGlyph.home:
      // `a1 1 0 0 1-1 1` などの角は、半径 1 の弧で丸める。
      path
        ..moveTo(3, 10.5)
        ..lineTo(12, 3)
        ..lineTo(21, 10.5)
        ..lineTo(21, 20)
        ..arcToPoint(const Offset(20, 21), radius: const Radius.circular(1))
        ..lineTo(15, 21)
        ..lineTo(15, 15)
        ..lineTo(9, 15)
        ..lineTo(9, 21)
        ..lineTo(4, 21)
        ..arcToPoint(const Offset(3, 20), radius: const Radius.circular(1))
        ..close();
    case AppIconGlyph.shop:
      polyline([(3, 9), (5, 4), (19, 4), (21, 9)]);
      polyline([(3, 9), (21, 9)]);
      polyline([(5, 9), (5, 20), (19, 20), (19, 9)]);
      polyline([(10, 20), (10, 14), (14, 14), (14, 20)]);
    case AppIconGlyph.clock:
      circle(12, 12, 9);
      polyline([(12, 7), (12, 12), (15, 14)]);
    case AppIconGlyph.plus:
      polyline([(12, 5), (12, 19)]);
      polyline([(5, 12), (19, 12)]);
    case AppIconGlyph.minus:
      polyline([(5, 12), (19, 12)]);
    case AppIconGlyph.camera:
      polyline([
        (4, 8),
        (7, 8),
        (9, 5),
        (15, 5),
        (17, 8),
        (20, 8),
        (20, 19),
        (4, 19),
      ]);
      path.close();
      circle(12, 13, 3.5);
    case AppIconGlyph.close:
      polyline([(6, 6), (18, 18)]);
      polyline([(18, 6), (6, 18)]);
    case AppIconGlyph.pencil:
      polyline([(4, 20), (8, 20), (19, 9), (15, 5), (4, 16)]);
      path.close();
      polyline([(13.5, 6.5), (17.5, 10.5)]);
    case AppIconGlyph.mapPin:
      // `s-7-6.2-7-11.5` の 1 つ目の制御点は、前が M なので今の点 (12, 21)。
      // `A7 7 0 0 1 19 9.5` は半径 7 の弧で、上を回って右へ。
      path
        ..moveTo(12, 21)
        ..cubicTo(12, 21, 5, 14.8, 5, 9.5)
        ..arcToPoint(const Offset(19, 9.5), radius: const Radius.circular(7))
        ..cubicTo(19, 14.8, 12, 21, 12, 21)
        ..close();
      circle(12, 9.5, 2.5);
    case AppIconGlyph.train:
      path.addRRect(
        RRect.fromLTRBR(5, 3, 19, 17, const Radius.circular(3)),
      );
      polyline([(5, 10), (19, 10)]);
      polyline([(8, 21), (10, 17)]);
      polyline([(16, 21), (14, 17)]);
    case AppIconGlyph.car:
      polyline([(4, 16), (4, 13), (6, 8), (18, 8), (20, 13), (20, 16)]);
      path.close();
      circle(8, 17, 1.6);
      circle(16, 17, 1.6);
    case AppIconGlyph.phone:
      // `a11 11 0 0 0 5 5` は半径 11 の弧で左回り、`A16 16 0 0 1 3 6` は半径 16 の弧。
      path
        ..moveTo(5, 4)
        ..lineTo(9, 4)
        ..lineTo(11, 9)
        ..lineTo(8.5, 10.5)
        ..arcToPoint(
          const Offset(13.5, 15.5),
          radius: const Radius.circular(11),
          clockwise: false,
        )
        ..lineTo(15, 13)
        ..lineTo(20, 15)
        ..lineTo(20, 19)
        ..arcToPoint(const Offset(18, 21), radius: const Radius.circular(2))
        ..arcToPoint(const Offset(3, 6), radius: const Radius.circular(16))
        ..arcToPoint(const Offset(5, 4), radius: const Radius.circular(2))
        ..close();
  }
  return path;
}
