#!/bin/sh
# アプリのアイコンと起動画面の画像を作り直す（要件 6）。
#
#   sh tool/app_icon/regenerate.sh
#
# 1. tool/app_icon/generate.py で、デザイン案から元画像（tool/app_icon/images/）と Web の起動画面の画像（web/splash/）を作る
# 2. flutter_launcher_icons と flutter_native_splash で、iOS・Android・Web の画像を作る（設定は pubspec.yaml の下）
# 3. ツールが余計に書き換えるファイルを元に戻す
#
# 2 つの生成ツールは、アプリの依存（pubspec.yaml の dev_dependencies）に入れると、開発用の依存（cli_util・coverage）の版が
# 下がる。そのため、このフォルダの pubspec.yaml（アプリには含めない）に入れて版を固定し、ツールのスクリプトを直接実行する。
# flutter_native_splash は Flutter の SDK に頼るので、`dart pub global` では動かない。
#
# 必要なもの: Python 3、Pillow、rsvg-convert（tool/app_icon/generate.py を参照）、fvm。
# fvm を使わない環境では `FLUTTER=flutter DART=dart sh tool/app_icon/regenerate.sh` のように指定する。
set -eu

cd "$(dirname "$0")/../.."

FLUTTER=${FLUTTER:-fvm flutter}
DART=${DART:-fvm dart}

# ツールが書き換えて、あとで git で元に戻すファイル。作業中の変更を消さないよう、変更があるときは始めない。
RESTORE="ios/Runner/Info.plist ios/Runner.xcodeproj/project.pbxproj ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json"
# shellcheck disable=SC2086
if ! git diff --quiet HEAD -- $RESTORE; then
  echo "次のファイルにコミットしていない変更があります。コミットするか戻してから実行してください: $RESTORE" >&2
  exit 1
fi

python3 tool/app_icon/generate.py

(cd tool/app_icon && $FLUTTER pub get >/dev/null)
PACKAGES=tool/app_icon/.dart_tool/package_config.json

# パッケージの置き場（pub のキャッシュの中）を package_config.json から引く。
package_root() {
  python3 -c '
import json, sys, urllib.parse
config = json.load(open(sys.argv[1]))
package = next(p for p in config["packages"] if p["name"] == sys.argv[2])
print(urllib.parse.urlparse(package["rootUri"]).path)
' "$PACKAGES" "$1"
}

$DART run --packages="$PACKAGES" "$(package_root flutter_launcher_icons)/bin/main.dart"
$DART run --packages="$PACKAGES" "$(package_root flutter_native_splash)/bin/create.dart"

# flutter_launcher_icons は、AppIcon の Contents.json を 1 行に詰めて古い iPad 用のサイズ（50・57・72）を足し、
# project.pbxproj の ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS を YES から AppIcon に書き換える。
# flutter_native_splash は、Info.plist の字下げを全部書き直し、UIStatusBarHidden を足す。どれも要らないので元に戻す。
# shellcheck disable=SC2086
git checkout -- $RESTORE
rm -f ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-50x50@*.png \
  ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-57x57@*.png \
  ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-72x72@*.png

# flutter_launcher_icons は web/manifest.json の最後の改行を消すので、足し直す。
if [ -n "$(tail -c 1 web/manifest.json)" ]; then
  printf '\n' >> web/manifest.json
fi

echo "アイコンと起動画面の画像を作り直しました。git diff で確かめてください。"
