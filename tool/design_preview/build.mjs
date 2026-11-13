#!/usr/bin/env node
// デザインの元データ（docs/design/）から、誰でも見られる静的なプレビューを生成する。
//
//   node tool/design_preview/build.mjs          生成する（web/client/design/ を作り直す）
//   node tool/design_preview/build.mjs --check  生成結果がコミット済みのものと同じか確かめる
//
// 入力:
//   docs/design/canvas.json   画面の並び順・グループ（見出しメモ）・メモ
//   docs/design/*.dc.html     Artifact の Design 形式の画面（1 ファイル 1 画面）
// 出力:
//   web/client/design/index.html          画面一覧（canvas.json の並びどおり）
//   web/client/design/screens/<名前>.html  画面ごとの静的 HTML（単体で開ける）
//
// 一覧ページのレイアウトはこのスクリプトだけで決まる。生成のたびに形が変わることはない。
// 出力ファイルは直接編集せず、元データを直してから生成し直すこと。
// 依存パッケージなし（Node.js 18 以上）。

import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const SRC_DIR = path.join(ROOT, 'docs/design');
const OUT_DIR = path.join(ROOT, 'web/client/design');
const GENERATED_NOTE =
  '<!-- 生成ファイル: tool/design_preview/build.mjs が docs/design/ から作成。直接編集しないこと。 -->';

// ---------------------------------------------------------------------------
// .dc.html を静的 HTML に描画する
// ---------------------------------------------------------------------------

function escapeHtml(value) {
  return String(value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function decodeEntities(text) {
  return text
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&amp;/g, '&');
}

function pick(source, re, file, what) {
  const m = source.match(re);
  if (!m) throw new Error(`${file}: ${what} が見つかりません`);
  return m;
}

/** {{ path }} の中身を値にする。式は使えない（Design 形式の決まり）。 */
function lookup(expr, scope, file) {
  const e = expr.trim();
  if (e === 'true') return true;
  if (e === 'false') return false;
  if (e === 'null') return null;
  if (/^-?\d+(\.\d+)?$/.test(e)) return Number(e);
  const str = e.match(/^(['"])(.*)\1$/);
  if (str) return str[2];
  if (!/^[\w$]+(\.[\w$]+)*$/.test(e)) {
    throw new Error(`${file}: {{ ${e} }} は単純な参照ではありません`);
  }
  let value = scope;
  for (const key of e.split('.')) {
    if (value == null || !(key in Object(value))) {
      throw new Error(`${file}: {{ ${e} }} の値がありません`);
    }
    value = value[key];
  }
  return value;
}

/** text の from 以降で、開始タグに対応する閉じタグの位置を探す（入れ子対応）。 */
function findClose(text, tag, from, file) {
  const re = new RegExp(`<${tag}\\b[^>]*>|</${tag}>`, 'g');
  re.lastIndex = from;
  let depth = 1;
  let m;
  while ((m = re.exec(text))) {
    depth += m[0].startsWith('</') ? -1 : 1;
    if (depth === 0) return { start: m.index, end: re.lastIndex };
  }
  throw new Error(`${file}: <${tag}> が閉じていません`);
}

function attr(openTag, name, file) {
  const m = openTag.match(new RegExp(`\\s${name}="([^"]*)"`));
  if (!m) throw new Error(`${file}: ${openTag} に ${name} がありません`);
  return m[1];
}

function holeOf(value) {
  const m = value.match(/^\{\{([^}]*)\}\}$/);
  return m ? m[1] : null;
}

/** 制御タグ（sc-for / sc-if）を展開してから、穴（{{ }}）を埋める。 */
function renderTemplate(text, scope, file) {
  let out = '';
  let pos = 0;
  const openRe = /<sc-(for|if)\b[^>]*>/g;
  let m;
  while ((m = openRe.exec(text))) {
    out += fillHoles(text.slice(pos, m.index), scope, file);
    const tag = `sc-${m[1]}`;
    const close = findClose(text, tag, openRe.lastIndex, file);
    const body = text.slice(openRe.lastIndex, close.start);
    if (tag === 'sc-for') {
      const list = lookup(holeOf(attr(m[0], 'list', file)) ?? '', scope, file);
      const as = attr(m[0], 'as', file);
      if (!Array.isArray(list)) throw new Error(`${file}: sc-for の list が配列ではありません`);
      list.forEach((item, index) => {
        out += renderTemplate(body, { ...scope, [as]: item, $index: index }, file);
      });
    } else {
      const cond = lookup(holeOf(attr(m[0], 'value', file)) ?? '', scope, file);
      if (cond) out += renderTemplate(body, scope, file);
    }
    pos = close.end;
    openRe.lastIndex = close.end;
  }
  return out + fillHoles(text.slice(pos), scope, file);
}

function fillHoles(text, scope, file) {
  // 属性の値がまるごと穴のとき: true/false は属性の有無にする（disabled など）。
  const withAttrs = text.replace(/\s([\w:-]+)="\{\{([^}]*)\}\}"/g, (_, name, expr) => {
    if (/^on[A-Z]/.test(name)) return ''; // イベントは静的プレビューでは使わない
    const value = lookup(expr, scope, file);
    if (value === true) return ` ${name}`;
    if (value === false || value == null) return '';
    return ` ${name}="${escapeHtml(value)}"`;
  });
  return withAttrs.replace(/\{\{([^}]*)\}\}/g, (_, expr) => {
    const value = lookup(expr, scope, file);
    return value == null ? '' : escapeHtml(value);
  });
}

/** renderVals() を実行して、テンプレートに渡す値を得る。 */
function runLogic(script, props, file) {
  const context = vm.createContext({});
  vm.runInContext(
    `class DCLogic {
       constructor(props) { this.props = props; this.state = {}; }
       setState(patch) { Object.assign(this.state, patch); }
       forceUpdate() {}
     }`,
    context,
  );
  const Component = vm.runInContext(`${script}\n;Component`, context, { filename: file });
  const instance = new Component(props);
  return instance.renderVals();
}

function renderScreen(file) {
  const source = fs.readFileSync(path.join(SRC_DIR, file), 'utf8');
  const lang = (source.match(/<html\b[^>]*\slang="([^"]*)"/) ?? [, 'ja'])[1];
  const title = pick(source, /<title>([\s\S]*?)<\/title>/, file, '<title>')[1].trim();
  const xdc = pick(source, /<x-dc>([\s\S]*)<\/x-dc>/, file, '<x-dc>')[1];
  const helmet = (xdc.match(/<helmet>([\s\S]*?)<\/helmet>/) ?? [, ''])[1].trim();
  const template = xdc.replace(/<helmet>[\s\S]*?<\/helmet>/, '').trim();
  const scriptTag = pick(
    source,
    /<script type="text\/x-dc"([^>]*)>([\s\S]*?)<\/script>/,
    file,
    'ロジックの <script>',
  );
  const propsAttr = scriptTag[1].match(/data-props='([^']*)'/);
  const propDefs = propsAttr ? JSON.parse(decodeEntities(propsAttr[1])) : {};
  const props = {};
  for (const [key, def] of Object.entries(propDefs)) {
    if (!key.startsWith('$') && def && 'default' in def) props[key] = def.default;
  }
  const vals = runLogic(scriptTag[2], props, file);
  const body = renderTemplate(template, vals, file)
    // 画面どうしのリンクを生成後のファイル名に合わせる
    .replace(/href="([\w-]+)\.dc\.html"/g, 'href="$1.html"');
  const preview = propDefs.$preview ?? {};
  return {
    title,
    width: preview.width,
    height: preview.height,
    html: `<!doctype html>
${GENERATED_NOTE}
<html lang="${lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>${title}</title>
${helmet}
</head>
<body>
${body}
</body>
</html>
`,
  };
}

// ---------------------------------------------------------------------------
// 一覧ページ
// ---------------------------------------------------------------------------

function buildIndex(canvas, screens) {
  const notes = Object.entries(canvas.notes ?? {}).map(([id, n]) => ({ id, ...n }));
  // 見出しメモ（kind: title1）の y で、画面とメモを段（グループ）に分ける
  const groups = notes
    .filter((n) => n.kind === 'title1')
    .sort((a, b) => a.y - b.y)
    .map((n) => ({ title: n.text, y: n.y, boards: [], notes: [] }));
  if (groups.length === 0) groups.push({ title: '', y: -Infinity, boards: [], notes: [] });
  const groupAt = (y) => [...groups].reverse().find((g) => y >= g.y) ?? groups[0];

  for (const file of canvas.order) {
    const board = canvas.boards[file];
    groupAt(board.y).boards.push({ file, ...board, screen: screens.get(file) });
  }
  const noteOrder = canvas.noteOrder ?? notes.map((n) => n.id);
  for (const id of noteOrder) {
    const n = canvas.notes[id];
    if (n && n.kind !== 'title1') groupAt(n.y).notes.push(n);
  }

  const card = (b) => {
    const name = b.file.replace(/\.dc\.html$/, '');
    return `      <figure class="card" style="--w: ${b.w}; --h: ${b.h}">
        <figcaption>${escapeHtml(b.title)}</figcaption>
        <div class="frame"><iframe src="screens/${name}.html" title="${escapeHtml(b.title)}" width="${b.w}" height="${b.h}" loading="lazy" tabindex="-1"></iframe></div>
        <a class="open" href="screens/${name}.html">この画面だけ開く</a>
      </figure>`;
  };
  const note = (n) =>
    `      <aside class="note note-${escapeHtml(n.fill ?? 'yellow')}">${escapeHtml(n.text)}</aside>`;

  const sections = groups
    .filter((g) => g.boards.length || g.notes.length)
    .map(
      (g) => `  <section>
    <h2>${escapeHtml(g.title)}</h2>
${g.notes.length ? `    <div class="notes">\n${g.notes.map(note).join('\n')}\n    </div>\n` : ''}    <div class="grid">
${g.boards.map(card).join('\n')}
    </div>
  </section>`,
    )
    .join('\n');

  return `<!doctype html>
${GENERATED_NOTE}
<html lang="ja">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>${escapeHtml(canvas.title)}</title>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Noto+Sans+JP:wght@400;500;700&amp;display=swap">
<style>
  :root { --bg: #F4F7FA; --surface: #FFFFFF; --text: #191C1F; --muted: #5A6168; --line: #D5DCE2; --accent: #2A75AA; }
  * { box-sizing: border-box; }
  body { margin: 0; background: var(--bg); color: var(--text); font-family: 'Noto Sans JP', system-ui, sans-serif; line-height: 1.6; }
  header, section { max-width: 1280px; margin: 0 auto; padding: 0 16px; }
  header { padding-top: 32px; padding-bottom: 8px; }
  h1 { margin: 0 0 4px; font-size: 24px; }
  header p { margin: 0; color: var(--muted); font-size: 14px; }
  h2 { margin: 32px 0 12px; font-size: 18px; border-left: 4px solid var(--accent); padding-left: 10px; }
  .notes { display: flex; flex-wrap: wrap; gap: 12px; margin-bottom: 16px; }
  .note { flex: 1 1 280px; max-width: 480px; padding: 12px 14px; border-radius: 8px; font-size: 13px; white-space: pre-line; }
  .note-orange { background: #FFF1DE; } .note-blue { background: #E3F0FA; } .note-yellow { background: #FFF6CC; }
  .note-green { background: #E2F4EA; } .note-pink { background: #FDE6EC; } .note-gray, .note-grey { background: #ECEFF2; }
  .grid { display: flex; flex-wrap: wrap; gap: 24px 20px; align-items: flex-start; }
  /* 画面は 0.75 倍で並べる。スマホ幅では画面幅に収まるよう縮める */
  .card { --scale: 0.75; margin: 0; width: min(calc(var(--w) * var(--scale) * 1px), 100%); }
  /* 見出しは 2 行分の高さをとり、長い見出しが折り返しても画面の上端がそろうようにする */
  .card figcaption { display: flex; align-items: flex-end; min-height: 3em; line-height: 1.5; font-size: 13px; font-weight: 500; margin-bottom: 6px; }
  .card .open { display: inline-block; margin-top: 6px; color: var(--accent); font-size: 12px; }
  .frame { position: relative; width: 100%; aspect-ratio: var(--w) / var(--h); overflow: hidden; border: 1px solid var(--line); border-radius: 12px; background: var(--surface); }
  .frame iframe { position: absolute; top: 0; left: 0; border: 0; transform-origin: 0 0; transform: scale(var(--fit, var(--scale))); }
  footer { max-width: 1280px; margin: 40px auto 0; padding: 16px 16px 32px; color: var(--muted); font-size: 12px; }
</style>
</head>
<body>
<header>
  <h1>${escapeHtml(canvas.title)}</h1>
  <p>画面のデザイン案です。数値や名前はすべて説明用のサンプルで、実際の動きはアプリで確かめます。</p>
</header>
<main>
${sections}
</main>
<footer>docs/design/ の元データから生成</footer>
<script>
  // 枠の幅に合わせて画面を縮小する（スマホ幅で 0.75 倍が入らないとき用）
  const fit = () => document.querySelectorAll('.frame').forEach((frame) => {
    const w = Number(getComputedStyle(frame.parentElement).getPropertyValue('--w'));
    frame.style.setProperty('--fit', String(frame.clientWidth / w));
  });
  addEventListener('resize', fit);
  fit();
</script>
</body>
</html>
`;
}

// ---------------------------------------------------------------------------

function build() {
  const canvas = JSON.parse(fs.readFileSync(path.join(SRC_DIR, 'canvas.json'), 'utf8'));
  const files = new Map();
  const screens = new Map();
  for (const file of canvas.order) {
    if (!canvas.boards[file]) throw new Error(`canvas.json: order の ${file} が boards にありません`);
    const screen = renderScreen(file);
    screens.set(file, screen);
    files.set(`screens/${file.replace(/\.dc\.html$/, '.html')}`, screen.html);
  }
  const unused = fs
    .readdirSync(SRC_DIR)
    .filter((f) => f.endsWith('.dc.html') && !canvas.order.includes(f));
  if (unused.length) throw new Error(`canvas.json の order にない画面があります: ${unused.join(', ')}`);
  files.set('index.html', buildIndex(canvas, screens));
  return files;
}

function listFiles(dir, base = dir) {
  if (!fs.existsSync(dir)) return [];
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const full = path.join(dir, e.name);
    return e.isDirectory() ? listFiles(full, base) : [path.relative(base, full)];
  });
}

const files = build();

if (process.argv.includes('--check')) {
  const existing = listFiles(OUT_DIR).sort();
  const expected = [...files.keys()].sort();
  const stale = expected.filter((rel) => {
    const p = path.join(OUT_DIR, rel);
    return !fs.existsSync(p) || fs.readFileSync(p, 'utf8') !== files.get(rel);
  });
  const extra = existing.filter((rel) => !files.has(rel));
  if (stale.length || extra.length) {
    console.error('web/client/design/ が元データと一致しません。生成し直してください:');
    for (const rel of stale) console.error(`  更新が必要: ${rel}`);
    for (const rel of extra) console.error(`  不要なファイル: ${rel}`);
    process.exit(1);
  }
  console.log(`web/client/design/ は最新です（${files.size} ファイル）`);
} else {
  fs.rmSync(OUT_DIR, { recursive: true, force: true });
  for (const [rel, content] of files) {
    const p = path.join(OUT_DIR, rel);
    fs.mkdirSync(path.dirname(p), { recursive: true });
    fs.writeFileSync(p, content);
  }
  console.log(`web/client/design/ に ${files.size} ファイルを生成しました`);
}
