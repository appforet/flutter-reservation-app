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

  /// 表示したい幅。`null` のときは、親が許す幅いっぱいに広げる（親が幅を決めない
  /// ときは [defaultWidth]）。
  ///
  /// どちらの場合も、親が許す大きさに収まるよう縦横の比を保ったまま縮める。
  final double? width;

  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = _resolveSize(constraints);
        // 表示する大きさに合わせて読み込み、1600×1200 のまま何枚もメモリに持たない。
        final cacheWidth = math.max(
          1,
          (size.width * MediaQuery.devicePixelRatioOf(context)).round(),
        );
        return SizedBox.fromSize(
          size: size,
          child: ClipRRect(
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
          ),
        );
      },
    );
  }

  Size _resolveSize(BoxConstraints constraints) {
    var resolvedWidth =
        width ??
        (constraints.hasBoundedWidth ? constraints.maxWidth : defaultWidth);
    resolvedWidth = math.min(resolvedWidth, constraints.maxWidth);
    if (constraints.hasBoundedHeight) {
      resolvedWidth = math.min(
        resolvedWidth,
        constraints.maxHeight * aspectRatio,
      );
    }
    return constraints.constrain(
      Size(resolvedWidth, resolvedWidth / aspectRatio),
    );
  }
}
