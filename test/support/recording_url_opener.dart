import 'package:reservation_app/core/url/url_opener.dart';

/// 開いたリンクを記録するだけの偽物。本物の電話やブラウザを開かない。
class RecordingUrlOpener implements UrlOpener {
  final opened = <Uri>[];

  /// [open] の結果（`false` は、開けるアプリがなかったとき）。
  bool result = true;

  /// [open] で投げるエラー。
  Exception? error;

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    final error = this.error;
    if (error != null) throw error;
    return result;
  }
}
