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

  /// 画像を読み込めなかったときに代わりに出す表示の key（テスト用）。
  static const ValueKey<String> errorKey = ValueKey('menu-image-error');

  final MenuImage image;

  /// 表示する幅。`null` のときは、親が許す幅いっぱいに広げる。
  final double? width;

  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: ClipRRect(
          borderRadius: borderRadius,
          child: Image.asset(
            image.assetPath,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            // 同梱の画像なので通常は失敗しないが、万一のときも画面を壊さない。
            errorBuilder: (context, error, stackTrace) => ColoredBox(
              key: errorKey,
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
          ),
        ),
      ),
    );
  }
}
