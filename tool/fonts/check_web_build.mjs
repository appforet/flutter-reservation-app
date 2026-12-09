// ビルドした Web 版（build/web）が、起動のときにフォントを外のサーバーから読まない形になっているかを確かめる（#234、要件 6-2）。
//
//   make build-web && make check-web-fonts
//
// Flutter の Web のエンジン（CanvasKit・Skwasm）は、起動のときに build/web/assets/FontManifest.json の
// フォントを読む。その一覧に Roboto という名前のフォントがないと、fonts.gstatic.com から Roboto を読む
// （flutter_web_sdk の lib/_engine/engine/canvaskit/fonts.dart と skwasm/skwasm_impl/font_collection.dart の
// loadAssetFonts）。ここでは、次の 3 つを確かめる。
//
//   1. 一覧に Roboto という名前のフォントがある
//   2. 一覧のファイルが、すべて build/web/assets の中にある
//   3. エンジンの条件を確かめた Flutter の版が、今の版（.fvmrc）と同じ
//
// build/web から fonts.gstatic.com の文字を探す方法は使えない。エンジンの既定の読み先として
// main.dart.js に必ず入っているため。
//
// 確かめられないこと: 同梱のフォントにない文字（絵文字・ハングルなど）を描くとき、エンジンは
// fonts.gstatic.com から Noto のフォントを取る（font_fallback_service.dart）。これは実行のときの動きなので、
// ビルドの生成物からは分からない。

import { existsSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

// エンジンの条件（上の loadAssetFonts）を読んで確かめた Flutter の版。
// .fvmrc を上げたら、エンジンのソースで条件が変わっていないことを確かめてから、ここを直す。
const VERIFIED_FLUTTER = "3.47.5";

const ENGINE_DEFAULT_FAMILY = "Roboto";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
const assetsDir = join(root, "build/web/assets");
const manifestPath = join(assetsDir, "FontManifest.json");

const errors = [];

const flutter = JSON.parse(readFileSync(join(root, ".fvmrc"), "utf8")).flutter;
if (flutter !== VERIFIED_FLUTTER) {
  errors.push(
    `Flutter の版（.fvmrc）が ${flutter} に変わっています。エンジンが Roboto を読みに行く条件を ` +
      `${VERIFIED_FLUTTER} のソースで確かめてあるので、新しい版でも同じかを確かめてから、` +
      "tool/fonts/check_web_build.mjs の VERIFIED_FLUTTER を直してください。",
  );
}

// 一覧がないときも、上の版の NG と一緒に出す（先に終わらせない）。
const hasManifest = existsSync(manifestPath);
if (!hasManifest) {
  errors.push(`${manifestPath} がありません。先に make build-web を実行してください。`);
}

const families = hasManifest ? JSON.parse(readFileSync(manifestPath, "utf8")) : [];

if (hasManifest && !families.some((family) => family.family === ENGINE_DEFAULT_FAMILY)) {
  errors.push(
    `FontManifest.json に ${ENGINE_DEFAULT_FAMILY} という名前のフォントがありません。` +
      "エンジンが fonts.gstatic.com から読みます（pubspec.yaml の fonts を確かめてください）。",
  );
}

for (const family of families) {
  for (const font of family.fonts) {
    if (/^[a-z][a-z0-9+.-]*:|^\/\//i.test(font.asset)) {
      errors.push(`${family.family} のファイルが、外の場所を指しています: ${font.asset}`);
    } else if (!existsSync(join(assetsDir, font.asset))) {
      errors.push(`${family.family} のファイルが build/web/assets にありません: ${font.asset}`);
    }
  }
}

if (errors.length > 0) {
  for (const error of errors) {
    console.error(`NG: ${error}`);
  }
  process.exit(1);
}

const count = families.reduce((sum, family) => sum + family.fonts.length, 0);
console.log(
  `OK: フォントは ${families.length} 種類・${count} ファイルで、すべて build/web/assets の中にあります` +
    `（${ENGINE_DEFAULT_FAMILY} を含む）。`,
);
