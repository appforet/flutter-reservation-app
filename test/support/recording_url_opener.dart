import 'package:reservation_app/core/url/url_opener.dart';

/// 開いたリンクを記録するだけの偽物。本物の電話やブラウザを開かない。
class RecordingUrlOpener implements UrlOpener {
  final opened = <Uri>[];

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return true;
  }
}
