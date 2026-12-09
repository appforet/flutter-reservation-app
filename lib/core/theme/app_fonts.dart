import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 同梱のフォント（要件 4、技術的な決定 2）。
///
/// `pubspec.yaml` の `fonts` に同梱し、実行時に取りに行かない。
/// ファイルは使う文字に絞ったサブセットで、作り方は `tool/fonts/subset_fonts.py`。
abstract final class AppFonts {
  /// 見出しのフォント（Zen Maru Gothic、500・700）。
  static const String heading = 'ZenMaruGothic';

  /// 本文のフォント（Noto Sans JP、400・500・700）。
  static const String body = 'NotoSansJP';

  /// 見出しのフォントにない文字（～ など）を出すときの代わりのフォント。
  /// 見出しの文字の様式には、[heading] と一緒に指定する。
  static const List<String> headingFallback = [body];

  /// Web のエンジンの既定のフォント（Roboto、400）。文字の様式には指定しない。
  ///
  /// Flutter の Web のエンジンは、この名前のフォントが同梱されていないと、
  /// 起動のときに fonts.gstatic.com から読む（#234）。そのために同梱している。
  static const String webEngineDefault = 'Roboto';

  /// ライセンス（SIL OFL・Apache 2.0）の表示のファイル。フォントの名前と、アセットの場所。
  static const Map<String, String> licenseAssets = {
    'Zen Maru Gothic': 'assets/fonts/ZenMaruGothic-OFL.txt',
    'Noto Sans JP': 'assets/fonts/NotoSansJP-OFL.txt',
    'Roboto': 'assets/fonts/Roboto-Apache-2.0.txt',
  };

  /// 同梱のフォントのライセンスを [LicenseRegistry] に登録する。
  ///
  /// 登録したライセンスは、`showLicensePage` などアプリの中のライセンスの一覧に出る。
  /// `main` で 1 回呼ぶ。中身は一覧を開いたときに読む。
  static void registerLicenses({AssetBundle? bundle}) {
    LicenseRegistry.addLicense(() async* {
      final assets = bundle ?? rootBundle;
      for (final MapEntry(key: font, value: path) in licenseAssets.entries) {
        yield LicenseEntryWithLineBreaks([font], await assets.loadString(path));
      }
    });
  }
}
