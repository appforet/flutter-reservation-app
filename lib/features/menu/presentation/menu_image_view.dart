import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:reservation_app/features/menu/domain/menu_image.dart';

/// メニューの画像を、横 4: 縦 3 の角を丸めた枠で表示する共通の部品。
///
/// 各画面はこの部品を使い、画像のパスを直接書かない。Firestore の `imageKey` から
/// 出すときは、`MenuImage.fromImageKey` で種類を求めてから渡す。
///
/// メニュー名は各画面が文字で出すので、画像は読み上げでは飾りとして扱う。
class MenuImageView extends StatelessWidget {
  const MenuImageView({
    required this.image,
    this.width,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    super.key,
  });

  /// 画像の縦横の比（横 / 縦）。同梱の画像は 1600×1200。
  static const double aspectRatio = 4 / 3;

  /// [width] を渡さず、親も幅を決めない場所（スクロールする `Column` の中の
  /// `Row` など）に置いたときの幅。
  static const double defaultWidth = 160;

  /// 画像を読み込めなかったときに代わりに出す表示の key（テスト用）。
  static const ValueKey<String> errorKey = ValueKey('menu-image-error');

  final MenuImage image;

  /// 表示したい幅。親が狭いときや、高さが足りないときは、縦横の比を保って縮める。
  ///
  /// 親が幅を強制して広げる場所（`AlertDialog` の `content` など）では、その幅で
  /// 表示する。ただし画像は渡した幅に合わせて読み込むので、広げられると少し
  /// ぼやける。ダイアログでは `Center` などで包み、渡した幅のまま出す。
  ///
  /// `null` のときは、親が許す幅いっぱいに広げる（親が幅を決めないときは
  /// [defaultWidth]）。高さだけが決まる場所では、縦横の比を保って高さに収める。
  /// ただし、この大きさの判定には `LayoutBuilder` を使うので、`null` のときは
  /// 中身の大きさを先に問い合わせる部品（`AlertDialog`・`IntrinsicHeight`・`Table`
  /// など）の中には置けない。そうした場所では必ず幅を渡す。
  final double? width;

  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final width = this.width;
    if (width != null) {
      // LayoutBuilder を使わないので、ダイアログなどの中にも置ける。
      // 幅の上限だけを決め、AspectRatio に高さの上限も見させて比を保つ。
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: AspectRatio(
          aspectRatio: aspectRatio,
          child: _image(context, width),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = _sizeToFill(constraints);
        return SizedBox.fromSize(
          size: size,
          child: _image(context, size.width),
        );
      },
    );
  }

  Widget _image(BuildContext context, double displayWidth) {
    // 表示する大きさに合わせて読み込み、1600×1200 のまま何枚もメモリに持たない。
    final cacheWidth = math.max(
      1,
      (displayWidth * MediaQuery.devicePixelRatioOf(context)).round(),
    );
    return ClipRRect(
      borderRadius: borderRadius,
      child: Image.asset(
        image.assetPath,
        fit: BoxFit.cover,
        cacheWidth: cacheWidth,
        excludeFromSemantics: true,
        // 同梱の画像なので通常は失敗しないが、万一のときも画面を壊さない。
        errorBuilder: (context, error, stackTrace) => ColoredBox(
          key: errorKey,
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
      ),
    );
  }

  /// [width] を渡さないときの大きさ。
  static Size _sizeToFill(BoxConstraints constraints) {
    var width = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : defaultWidth;
    if (constraints.hasBoundedHeight) {
      width = math.min(width, constraints.maxHeight * aspectRatio);
    }
    return constraints.constrain(Size(width, width / aspectRatio));
  }
}
