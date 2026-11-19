import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:url_launcher/url_launcher.dart';

part 'url_opener.g.dart';

/// リンク（`tel:` など）を開く処理。テストでは記録するだけの偽物に差し替え、
/// 本物の電話やブラウザを開かない（#33 技術的な決定 8）。
// 実装を差し替えるためのインターフェースなので、メソッドは 1 つでよい。
// ignore: one_member_abstracts
abstract interface class UrlOpener {
  /// [uri] を開く。開けなかったときは `false`。
  Future<bool> open(Uri uri);
}

/// `url_launcher` でリンクを開く。
class LauncherUrlOpener implements UrlOpener {
  const LauncherUrlOpener();

  @override
  Future<bool> open(Uri uri) => launchUrl(uri);
}

/// リンクを開く処理。
@Riverpod(keepAlive: true)
UrlOpener urlOpener(Ref ref) => const LauncherUrlOpener();

/// 電話番号（「00-0000-0000」の形）から、電話をかける `tel:` の URL を作る。
/// 店舗の電話番号は ARB の `storePhoneNumber` に置く。
Uri telUri(String phoneNumber) =>
    Uri(scheme: 'tel', path: phoneNumber.replaceAll(RegExp('[^0-9+]'), ''));
