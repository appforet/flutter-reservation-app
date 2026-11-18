// Node.js の版が package.json の engines に合っているかを確かめる（Makefile から呼ぶ）。
// 合わない版では `.ts` を実行できず、「Unknown file extension」のような分かりにくいエラーになるので、
// 先にここで止める。古い Node.js でも動くように、このファイルだけは JavaScript（CommonJS）で書く。
//
// npm の engine-strict は使わない。依存パッケージの宣言まで厳しく確かめるので、
// Firebase CLI が対応を宣言していない版（Node.js 26 など）では、インストールそのものが止まる。
// ここでは、スクリプトが動く下限だけを確かめる。手元と CI では、Firebase CLI が対応している 24 を使う。
const required = require('./package.json').engines.node; // 例: ">=24.12"
const [needMajor, needMinor] = required.match(/\d+/g).map(Number);
const [major, minor] = process.versions.node.split('.').map(Number);

if (major < needMajor || (major === needMajor && minor < needMinor)) {
  console.error(
    `Node.js ${required} が必要です（今の版は ${process.version}）。` +
      'tool/firebase のスクリプトとテストは、この版より古い Node.js では動きません。\n' +
      'エミュレータの起動とプレビューだけなら、別に入れた Firebase CLI を ' +
      '`make emulators FIREBASE=firebase` のように指定して使えます。',
  );
  process.exit(1);
}
