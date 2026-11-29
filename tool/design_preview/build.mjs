#!/usr/bin/env node
// デザインの元データ（docs/design/）から、誰でも見られる静的なプレビューを生成する。
//
//   node tool/design_preview/build.mjs          生成する（docs/client/design/ を作り直す）
//   node tool/design_preview/build.mjs --check  生成結果がコミット済みのものと同じか確かめる
//
// 入力:
//   docs/design/canvas.json   画面の並び順・グループ（見出しメモ）・メモ
//   docs/design/*.dc.html     Artifact の Design 形式の画面（1 ファイル 1 画面）
//   このファイルの SCREEN_FLOW  画面遷移図に載せる画面・つながり・矢印の言葉
// 出力:
//   docs/client/design/index.html          画面一覧（canvas.json の並びどおり）
//   docs/client/design/screens/<名前>.html  画面ごとの静的 HTML（単体で開ける）
//   docs/client/screen-flow.html           画面遷移図（素人向けのページ。SCREEN_FLOW から作る）
//   docs/screen-flow.md                   画面遷移図の Markdown 版（GitHub の上で読める。SCREEN_FLOW から作る）
//
// docs/screen-flow.md に貼る画像（docs/screen-flow/ の PNG）は、ブラウザで撮るので、このスクリプトでは作らない。
// capture.mjs で撮り直す。--check では、画像の中身は比べず、要る画像がそろっているか・要らない画像がないかだけを見る
// （PNG はフォントや OS で 1 ピクセル単位に変わるので、撮り直して同じかは比べられない）。
//
// 一覧ページのレイアウトはこのスクリプトだけで決まる。生成のたびに形が変わることはない。
// 出力ファイルは直接編集せず、元データを直してから生成し直すこと。
// docs/client/design/ は丸ごと作り直すが、docs/client/ の直下は screen-flow.html だけを書く
// （手書きの index.html と reservation-overview.html には触らない）。
// 依存パッケージなし（Node.js 18 以上）。

import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const SRC_DIR = path.join(ROOT, 'docs/design');
const OUT_DIR = path.join(ROOT, 'docs/client/design');
const FLOW_FILE = path.join(ROOT, 'docs/client/screen-flow.html');
/** GitHub の上でそのまま読める画面遷移図（Markdown）と、そこに貼る画像のフォルダ。画像は capture.mjs が撮る。 */
const FLOW_DOC_FILE = path.join(ROOT, 'docs/screen-flow.md');
const FLOW_IMAGE_DIR = path.join(ROOT, 'docs/screen-flow');
const GENERATED_NOTE =
  '<!-- 生成ファイル: tool/design_preview/build.mjs が docs/design/ から作成。直接編集しないこと。 -->';

/**
 * 画面遷移図から画面を開くときに、URL の後ろに付ける印。
 *
 * デザイン案の画面は、縦に長い内容をそのままの高さ（例: ホームは 1320px）で描き、下のタブ
 * （nav）や「確認画面へ」のボタンを、その一番下に置いている。上から 844px だけを切り出すと、
 * それらが図に出ない（#102）。この印を付けて開いたときだけ、画面の外枠の高さを開いた枠
 * （iframe）の高さにする。どの画面も「上のバー・中身（flex:1; overflow-y:auto; min-height:0）・
 * 下のタブやボタン」の縦の並びなので、端末で開いたときと同じく、中身だけが縮んで切れる。
 * 印のないとき（一覧・説明資料・「実物の大きさで開く」）は、今までどおり全体を描く。
 * 縮める中身は縦の flex なので、そのままだと中の行（例: スタッフの予約一覧の日付の行・絞り込みの行）が
 * スクロールせずに縮んで潰れる。中の行は縮めず（flex-shrink: 0）、はみ出た分を中身のスクロールで隠す。
 */
const PHONE_FRAME_HASH = '#phone';
/**
 * PHONE_FRAME_HASH に加えて、下のタブ（nav）を隠す印。デザイン案にはログインしていない人の
 * お店の画面がなく、タブのあるお店（ShopInfo）を使い回すので、その図にだけ付ける（SCREEN_FLOW の hideTabs）。
 */
const PHONE_FRAME_NO_TABS_HASH = '#phone-notabs';
const PHONE_FRAME_HEAD = `<style>html.phone body > :first-child { height: 100vh !important; } html.phone body > :first-child > [style*="overflow-y:auto"] > * { flex-shrink: 0 !important; } html.notabs body > :first-child > nav { display: none !important; }</style>
<script>if (location.hash === '${PHONE_FRAME_HASH}' || location.hash === '${PHONE_FRAME_NO_TABS_HASH}') document.documentElement.classList.add('phone'); if (location.hash === '${PHONE_FRAME_NO_TABS_HASH}') document.documentElement.classList.add('notabs');</script>`;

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

/**
 * 1 ファイルに画面が 1 つだけあることを確かめる。手で直したときに古い画面が残ったり、
 * 2 つの画面がつながったりしても、生成と --check が黙って通らないようにする。
 */
function checkStructure(source, file) {
  const count = (re) => (source.match(re) ?? []).length;
  const errors = [];
  for (const [what, re] of [
    ['<html>', /<html\b/g],
    ['<body>', /<body\b/g],
    ['<x-dc>', /<x-dc>/g],
    ['</x-dc>', /<\/x-dc>/g],
    ['ロジックの <script>（data-dc-script）', /<script type="text\/x-dc"/g],
  ]) {
    const n = count(re);
    if (n !== 1) errors.push(`${what} が ${n} 個あります（1 個だけにする）`);
  }
  const end = source.lastIndexOf('</html>');
  if (end === -1 || source.slice(end + '</html>'.length).trim() !== '') {
    errors.push('</html> の後ろに何かがあるか、</html> がありません');
  }
  if (errors.length) throw new Error(`${file}: 画面のファイルの形が正しくありません:\n  ${errors.join('\n  ')}`);
}

function renderScreen(file) {
  const source = fs.readFileSync(path.join(SRC_DIR, file), 'utf8');
  checkStructure(source, file);
  const lang = (source.match(/<html\b[^>]*\slang="([^"]*)"/) ?? [, 'ja'])[1];
  const title = pick(source, /<title>([\s\S]*?)<\/title>/, file, '<title>')[1].trim();
  const xdc = pick(source, /<x-dc>([\s\S]*?)<\/x-dc>/, file, '<x-dc>')[1];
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
${PHONE_FRAME_HEAD}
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
// 画面遷移図（docs/client/screen-flow.html）
// ---------------------------------------------------------------------------

/**
 * 画面のつながりの定義。図と、図の下の番号付きの手順の文章は、どちらもこの定義から作る。
 *
 * - screens:  載せる画面（canvas.json のファイル名 → 図に出す名前）。図に出す名前は、今のアプリの画面の
 *             呼び方にそろえるため、canvas.json の title（デザイン案の画面の名前）とは別に書く。
 *             呼び方は、docs/architecture.md の機能の表・説明での画面の呼び方（例: 管理者のホーム・
 *             スタッフの予約一覧・お店・メニュー管理）に合わせる。画面の上に出す題（ARB の *Title。
 *             例: 管理者メニュー・予約管理・お店情報）とは、同じとは限らない。
 * - excluded: 載せない画面と、その理由。canvas.json の画面は、screens か excluded のどちらかに必ず入れる
 *             （どちらにもない画面があると、生成も --check もエラーにする）。
 * - diagrams: 図ごとの見出し・補足・つながり。flow は出発点の画面から始まる木で、
 *             next の矢印が 2 本以上あると、そこで枝分かれして縦に並ぶ。
 *             矢印の言葉（action）は次のどれか。
 *               { button: 'X' }  画面のボタン「X」を押す
 *               { tab: 'X' }     下のタブの「X」を押す
 *               { act: '…' }     ボタン以外の操作（例: メニューを選ぶ）
 *             画面に hideTabs: true を付けると、その図でだけ、デザイン案の下のタブを隠す
 *             （タブのないアプリの画面に、タブのあるデザイン案を使い回すとき）。
 */
const SCREEN_FLOW = {
  screens: {
    'Welcome.dc.html': 'ようこそ',
    'Login.dc.html': 'ログイン',
    'SignUp.dc.html': 'アカウント登録',
    'Home.dc.html': 'ホーム',
    'BookMenu.dc.html': 'メニュー選択',
    'BookDate.dc.html': '日時選択',
    'BookConfirm.dc.html': '内容の確認',
    'BookDone.dc.html': '完了',
    'ShopInfo.dc.html': 'お店',
    'MyPage.dc.html': 'マイページ',
    'ReservationDetail.dc.html': '予約詳細',
    'ProfileEdit.dc.html': 'プロフィール編集',
    'AdminDashboard.dc.html': '管理者のホーム',
    'AdminReservations.dc.html': 'スタッフの予約一覧',
    'AdminSchedule.dc.html': '営業時間・予約枠',
    'AdminMenu.dc.html': 'メニュー管理',
    'AdminMenuEdit.dc.html': 'メニュー登録',
  },
  excluded: {
    'Main.dc.html': '起動中に一瞬だけ出る画面で、ボタンで移る先ではないため',
    'PasswordReset.dc.html': '今のアプリにはない画面のため',
    'Notifications.dc.html': '今のアプリにはない画面のため',
    'Settings.dc.html': '今のアプリにはない画面のため',
    'AdminShopEdit.dc.html': '今のアプリにはない画面のため',
    'AdminNotice.dc.html': '今のアプリにはない画面のため',
    'ColorPatterns.dc.html': '画面ではなく、配色の候補の一覧のため',
    'AppIcon.dc.html': '画面ではなく、アプリのアイコンとロゴの案のため',
    'DialogsUser.dc.html': '画面ではなく、お客様の画面で出すダイアログの一覧のため',
    'DialogsAdmin.dc.html': '画面ではなく、管理者の画面で出すダイアログの一覧のため',
    'SheetsToasts.dc.html': '画面ではなく、ボトムシート・トースト・バナーの一覧のため',
  },
  diagrams: [
    {
      id: 'start',
      heading: 'はじめに: ログインとアカウント登録',
      notes: [
        'アプリを開くと、ようこそが開きます。ログインしていない人がほかの画面の URL を開いたときも、ようこそに移ります。',
        'お客さんとしてログインするとホームが、スタッフとしてログインすると管理者のホームが開きます。そこから先は、下の図を見てください。',
        '「お客さんとして試す」「スタッフとして試す」は、公開デモでアカウントを作らずに試すためのボタンで、アプリのログイン画面（とアカウント登録の画面の「お客さんとして試す」）にだけあります。お店で使うアプリにはないボタンなので、デザイン案の画面には描いていません。',
        '「登録せずにお店の情報を見る」で、ログインしなくても、お店の営業時間・定休日・電話番号を見られます。下のタブはなく、「戻る」でようこそに戻ります。「電話する」はログインしなくても使え、「予約する」はログイン画面に進みます。',
        'ログイン画面とアカウント登録の画面の「戻る」で、ようこそに戻ります。ログイン画面の「新規登録」でも、アカウント登録の画面が開きます。',
        '公開デモでは、アカウント登録の画面で入力はできますが、「登録する」は押せません。その下の「お客さんとして試す」から、ログイン画面と同じお客さんのお試しで入れます。',
        '開発環境（Firebase のエミュレータに接続したもの）では、「登録する」で登録でき、そのままホームに進みます。',
        'ログイン画面の「Appleでサインイン」「Googleでログイン」は準備中で、押すと「準備中です」と出ます（画面は移動しないので、矢印にはしていません）。',
        'お客さんはスタッフの画面を開けず、スタッフはお客さんの画面を開けません。',
      ],
      flow: {
        screen: 'Welcome.dc.html',
        next: [
          { action: { button: 'ログイン' }, to: {
            screen: 'Login.dc.html',
            next: [
              { action: { button: 'お客さんとして試す' }, to: { screen: 'Home.dc.html' } },
              { action: { button: 'スタッフとして試す' }, to: { screen: 'AdminDashboard.dc.html' } },
            ],
          } },
          { action: { button: 'アカウントを作成' }, to: {
            screen: 'SignUp.dc.html',
            next: [{ action: { button: 'お客さんとして試す' }, to: { screen: 'Home.dc.html' } }],
          } },
          { action: { button: '登録せずにお店の情報を見る' }, to: {
            screen: 'ShopInfo.dc.html',
            hideTabs: true, // ログインしていない人のお店には下のタブがない
            next: [{ action: { button: '予約する' }, to: { screen: 'Login.dc.html' } }],
          } },
        ],
      },
    },
    {
      id: 'customer',
      heading: 'お客さん: 予約する',
      notes: [
        'ホームの「予約する」・メニューの「一覧」と、下のタブの「予約する」は、どれもメニュー選択に進みます（日時選択はメニューを選んでから開くため）。',
        'デザイン案のホームにある「今日の空き時間」は、アプリでは出しません（時刻を押しても、その時刻を選んだ状態で予約に進めないため）。',
        'ホームのメニューのカードを押すと、メニュー選択を飛ばして、そのメニューの日時選択が開きます。日時選択で「戻る」を押すと、メニュー選択に戻ります。',
        '完了の画面からは、ホームに戻ることも、下のタブの「予約する」から続けて次の予約をすることもできます。',
        '下のタブ（「ホーム」「予約する」「お店」「マイページ」）で、いつでも行き来できます。',
      ],
      flow: {
        screen: 'Home.dc.html',
        next: [{ action: { act: '「予約する」か、下のタブの「予約する」を押す' }, to: {
          screen: 'BookMenu.dc.html',
          next: [{ action: { act: 'メニューを選んで「日時を選ぶ」を押す' }, to: {
            screen: 'BookDate.dc.html',
            next: [{ action: { act: '空いている時間（◎）を選んで「確認画面へ」を押す' }, to: {
              screen: 'BookConfirm.dc.html',
              next: [{ action: { button: '予約を確定する' }, to: {
                screen: 'BookDone.dc.html',
                next: [{ action: { button: 'ホームに戻る' }, to: { screen: 'Home.dc.html' } }],
              } }],
            } }],
          } }],
        } }],
      },
    },
    {
      id: 'mypage',
      heading: 'お客さん: 予約を確かめる・プロフィールを直す',
      notes: [
        'ホームの「予約内容を確認」でも、次の予約の予約詳細が開きます。',
        '予約詳細で予約をキャンセルするときは、確認の表示が出ます（画面は移動しないので、矢印にはしていません）。',
        'プロフィール編集では、お名前・フリガナ・電話番号・生年月日・お身体についてを直せます。「保存する」でマイページに戻り、直したお名前がすぐに出ます。保存せずに戻ろうとしたときは、確認の表示が出ます（画面は移動しないので、矢印にはしていません）。',
        'ログアウトは、マイページの下にあります。ログアウトすると、ようこそに戻ります。',
      ],
      flow: {
        screen: 'Home.dc.html',
        next: [{ action: { act: '下のタブの「マイページ」を押す' }, to: {
          screen: 'MyPage.dc.html',
          next: [
            { action: { act: '予約を押す' }, to: { screen: 'ReservationDetail.dc.html' } },
            { action: { act: '「プロフィール編集」を押す' }, to: {
              screen: 'ProfileEdit.dc.html',
              next: [{ action: { button: '保存する' }, to: { screen: 'MyPage.dc.html' } }],
            } },
          ],
        } }],
      },
    },
    {
      id: 'shop',
      heading: 'お客さん: お店の情報を見る',
      notes: [
        'お店では、営業時間・定休日・電話番号を見られます。「電話する」でお店に電話をかけ、「予約する」でメニュー選択に進みます。',
      ],
      flow: {
        screen: 'Home.dc.html',
        next: [{ action: { act: '「お店の情報・アクセス」か、下のタブの「お店」を押す' }, to: {
          screen: 'ShopInfo.dc.html',
          next: [{ action: { button: '予約する' }, to: { screen: 'BookMenu.dc.html' } }],
        } }],
      },
    },
    {
      id: 'staff',
      heading: 'スタッフ: お店を管理する',
      notes: [
        'スタッフとしてログインすると、管理者のホームが開きます。本日・今週の予約の件数、本日の空きの枠数、本日のスケジュールを見られます。',
        '下のタブ（「ホーム」「予約」「メニュー」「店舗」）で、いつでも行き来できます。「店舗」のタブでは、営業時間・予約枠が開きます。',
        '図の画面はデザイン案なので、営業時間・予約枠とメニュー登録には下のタブがありません。アプリでは、これらの画面でも下のタブが出ます。',
        '営業時間・予約枠の「戻る」で、管理者のホームに戻ります。',
        'ログアウトは、管理者のホームの右上にあります。ログアウトすると、ようこそに戻ります。',
      ],
      flow: {
        screen: 'AdminDashboard.dc.html',
        next: [
          { action: { act: '「予約一覧」か、下のタブの「予約」を押す' }, to: { screen: 'AdminReservations.dc.html' } },
          { action: { act: '「営業時間・予約枠」か、下のタブの「店舗」を押す' }, to: { screen: 'AdminSchedule.dc.html' } },
          { action: { act: '「メニューを登録」か、下のタブの「メニュー」を押す' }, to: {
            screen: 'AdminMenu.dc.html',
            next: [{ action: { act: 'メニューを選ぶか、「新しいメニューを登録」を押す' }, to: { screen: 'AdminMenuEdit.dc.html' } }],
          } },
        ],
      },
    },
  ],
};

/**
 * 図の寸法（px）。本文の幅（1040px）に収めることはやめ、矢印の言葉が読めることを優先する。
 * 前は 7 枚を本文の幅に収めるため矢印を 46px にしていて、言葉が 1 行 3〜4 文字で縦に長く折り返し、読めなかった。
 * いまは、いちばん長い言葉（空いている時間（◎）を選んで「確認画面へ」を押す）が 2 行に収まる幅にしている。
 * 図は本文の幅を超えるので、横にスクロールして見る（狭いときと同じく、ヒントを出す）。
 * docs/screen-flow/ の図の画像は、スクロールを止めて全体を撮る（capture.mjs）。
 */
const FLOW_SIZE = {
  screen: 150, // 縮小した画面の幅（実物 390px の約 38%）
  arrow: 168, // 矢印 1 本の幅（12px の文字で 1 行 13 文字ほど）
  fork: 16, // 枝分かれの縦線までの幅
  caption: 28, // 画面の名前の行の高さ
  pad: 8, // 図のまわりの余白（キーボードで移動したときの枠が切れないようにする）
};

/**
 * 画面遷移図で、縮小して見せる画面の大きさ（px）。スマホ 1 台の画面の大きさにする。
 * 縦に長い画面は、この高さの端末で開いたときと同じく、上のバーと下のタブ・ボタンを残して、
 * 間の中身だけが切れる（PHONE_FRAME_HEAD）。
 */
const FLOW_VIEWPORT = { width: 390, height: 844 };

const arrowText = (action) =>
  action.button ? `「${action.button}」` : action.tab ? `下のタブ「${action.tab}」` : action.act;
const stepText = (action) =>
  action.button
    ? `「${action.button}」を押す`
    : action.tab
      ? `下のタブの「${action.tab}」を押す`
      : action.act;

/** 定義の誤りを探す。canvas.json の画面がどちらの一覧にもない・存在しない画面を指しているなど。 */
function validateScreenFlow(canvas) {
  const errors = [];
  const exists = (file) => Object.hasOwn(canvas.boards, file) && canvas.order.includes(file);
  for (const file of Object.keys(SCREEN_FLOW.screens)) {
    if (!exists(file)) errors.push(`載せる画面の ${file} が canvas.json にありません`);
    if (Object.hasOwn(SCREEN_FLOW.excluded, file)) {
      errors.push(`${file} が、載せる画面と載せない画面の両方にあります`);
    }
  }
  for (const file of Object.keys(SCREEN_FLOW.excluded)) {
    if (!exists(file)) errors.push(`載せない画面の ${file} が canvas.json にありません`);
  }
  for (const file of canvas.order) {
    if (!Object.hasOwn(SCREEN_FLOW.screens, file) && !Object.hasOwn(SCREEN_FLOW.excluded, file)) {
      errors.push(
        `canvas.json の ${file} が、画面遷移図の載せる画面（SCREEN_FLOW.screens）にも載せない画面（SCREEN_FLOW.excluded）にもありません`,
      );
    }
  }
  const used = new Set();
  const visit = (node, where) => {
    if (!Object.hasOwn(SCREEN_FLOW.screens, node.screen)) {
      errors.push(`${where}: 矢印の先の ${node.screen} が、載せる画面（SCREEN_FLOW.screens）にありません`);
    }
    used.add(node.screen);
    for (const edge of node.next ?? []) {
      const kinds = ['button', 'tab', 'act'].filter((k) => edge.action?.[k]);
      if (kinds.length !== 1) errors.push(`${where}: ${node.screen} から出る矢印の言葉（action）が正しくありません`);
      visit(edge.to, where);
    }
  };
  for (const d of SCREEN_FLOW.diagrams) visit(d.flow, d.heading);
  for (const file of Object.keys(SCREEN_FLOW.screens)) {
    if (!used.has(file)) errors.push(`載せる画面の ${file} が、どの図にも出てきません`);
  }
  if (errors.length) {
    throw new Error(`画面遷移図の定義（SCREEN_FLOW）に誤りがあります:\n  ${errors.join('\n  ')}`);
  }
}

const VOID_TAGS = new Set(['area', 'br', 'col', 'hr', 'img', 'input', 'link', 'meta', 'source', 'wbr']);

/**
 * 生成した画面のページの、画面の外枠（body の最初の子）と、その直接の子（タグの名前と属性）。
 * 外枠が body の最初の要素の div でなければ null。
 */
function phoneFrameOf(html) {
  const body = (html.match(/<body>([\s\S]*)<\/body>/) ?? [, ''])[1];
  const root = body.match(/^\s*<div\b([^>]*)>/);
  if (!root) return null;
  const children = [];
  const re = /<(\/?)([a-zA-Z][\w-]*)\b([^>]*?)(\/?)>/g;
  re.lastIndex = root.index + root[0].length;
  let depth = 0;
  let m;
  while ((m = re.exec(body))) {
    const [, closing, tag, attrs, selfClosing] = m;
    if (closing) {
      if (depth === 0) break; // 外枠の閉じタグ
      depth -= 1;
      continue;
    }
    if (depth === 0) children.push({ tag: tag.toLowerCase(), attrs });
    if (!selfClosing && !VOID_TAGS.has(tag.toLowerCase())) depth += 1;
  }
  return { attrs: root[1], children };
}

/**
 * PHONE_FRAME_HEAD が前提にする画面のつくりを確かめる（デザイン案が変わって崩れたら、生成も --check も失敗させる）。
 * - 画面の外枠が、body の最初の子の div である（高さを枠に合わせる対象）
 * - FLOW_VIEWPORT より縦に長い画面は、外枠の直接の子に、縮んで切れる中身（flex:1・overflow-y:auto・min-height:0）がある
 * - hideTabs を付けた画面は、外枠の直接の子に、隠す下のタブ（nav）がある
 */
function validatePhoneFrames(screens) {
  const errors = [];
  const visit = (node) => {
    const screen = screens.get(node.screen);
    const frame = screen && phoneFrameOf(screen.html);
    if (!frame) {
      errors.push(`${node.screen}: body の最初の子が、画面の外枠の <div> になっていません`);
    } else {
      const style = (attrs) => (attrs.match(/\sstyle="([^"]*)"/) ?? [, ''])[1].replace(/\s/g, '');
      const scrolls = frame.children.some((c) =>
        ['flex:1', 'overflow-y:auto', 'min-height:0'].every((d) => style(c.attrs).includes(d)) &&
        // PHONE_FRAME_HEAD の [style*="overflow-y:auto"] が当たるように、空白なしで書かれていることも確かめる
        c.attrs.includes('overflow-y:auto'),
      );
      if (screen.height > FLOW_VIEWPORT.height && !scrolls) {
        errors.push(
          `${node.screen}: 縦に長い画面なのに、外枠の直接の子に、縮む中身（flex:1; overflow-y:auto; min-height:0）がありません`,
        );
      }
      if (node.hideTabs && !frame.children.some((c) => c.tag === 'nav')) {
        errors.push(`${node.screen}: hideTabs を付けたのに、外枠の直接の子に下のタブ（<nav>）がありません`);
      }
    }
    for (const edge of node.next ?? []) visit(edge.to);
  };
  for (const d of SCREEN_FLOW.diagrams) visit(d.flow);
  if (errors.length) {
    throw new Error(`画面遷移図で端末の大きさに合わせられない画面があります（PHONE_FRAME_HEAD）:\n  ${[...new Set(errors)].join('\n  ')}`);
  }
}

/** 図の幅（px）。これより狭いときは、図だけを横にスクロールして見る。 */
function flowWidth(node) {
  const next = node.next ?? [];
  if (next.length === 0) return FLOW_SIZE.screen;
  const rest = Math.max(...next.map((e) => FLOW_SIZE.arrow + flowWidth(e.to)));
  return FLOW_SIZE.screen + (next.length > 1 ? FLOW_SIZE.fork : 0) + rest;
}

function flowNode(file, screens, indent, hideTabs = false) {
  const name = SCREEN_FLOW.screens[file];
  const page = `design/screens/${file.replace(/\.dc\.html$/, '.html')}`;
  const screen = screens.get(file);
  return `${indent}<figure class="node">
${indent}  <figcaption>${escapeHtml(name)}</figcaption>
${indent}  <div class="shot" style="--w: ${screen.width}"><iframe src="${page}${hideTabs ? PHONE_FRAME_NO_TABS_HASH : PHONE_FRAME_HASH}" title="${escapeHtml(name)}の画面" width="${FLOW_VIEWPORT.width}" height="${FLOW_VIEWPORT.height}" loading="lazy" tabindex="-1" inert></iframe></div>
${indent}  <a class="open" href="${page}" aria-label="${escapeHtml(name)}の画面を実物の大きさで開く"></a>
${indent}</figure>`;
}

function flowArrow(action, indent) {
  return `${indent}<div class="arrow"><span class="label">${escapeHtml(arrowText(action))}</span><span class="line" aria-hidden="true"></span></div>`;
}

/** 画面と、そこから出る矢印・その先を 1 行に並べる。枝分かれは縦に並べる。 */
function flowRow(node, screens, indent) {
  const next = node.next ?? [];
  const parts = [flowNode(node.screen, screens, `${indent}  `, node.hideTabs)];
  if (next.length === 1) {
    parts.push(flowArrow(next[0].action, `${indent}  `));
    parts.push(flowRow(next[0].to, screens, `${indent}  `));
  } else if (next.length > 1) {
    const branches = next.map(
      (e) => `${indent}    <div class="branch">
${flowArrow(e.action, `${indent}      `)}
${flowRow(e.to, screens, `${indent}      `)}
${indent}    </div>`,
    );
    parts.push(`${indent}  <div class="branches">\n${branches.join('\n')}\n${indent}  </div>`);
  }
  return `${indent}<div class="row">\n${parts.join('\n')}\n${indent}</div>`;
}

/** 図と同じつながりを、出発点から順に「〜の画面で…する → 次の画面」の文章にする。 */
function flowSteps(node) {
  return (node.next ?? []).flatMap((e) => [
    `${SCREEN_FLOW.screens[node.screen]}の画面で、${stepText(e.action)} → ${SCREEN_FLOW.screens[e.to.screen]}`,
    ...flowSteps(e.to),
  ]);
}

function buildScreenFlow(screens) {
  const s = FLOW_SIZE;
  // 縦に長い画面もあるので、どの画面も FLOW_VIEWPORT の高さの端末で開いたときの見た目にして並べる（PHONE_FRAME_HEAD）。
  // 幅がそろっていないと縮小の倍率が変わるので、幅は FLOW_VIEWPORT と同じであることを確かめる。
  const widths = Object.keys(SCREEN_FLOW.screens).filter(
    (file) => screens.get(file).width !== FLOW_VIEWPORT.width,
  );
  if (widths.length) {
    throw new Error(`画面遷移図に載せる画面の幅が ${FLOW_VIEWPORT.width}px ではありません: ${widths.join(', ')}`);
  }
  const height = Math.round((s.screen * FLOW_VIEWPORT.height) / FLOW_VIEWPORT.width);

  const diagrams = SCREEN_FLOW.diagrams.map((d) => {
    const width = flowWidth(d.flow) + s.pad * 2;
    return {
      ...d,
      width,
      // 図が収まらない幅になったら、「横に動かして見られます」を出す
      css: `@container flow-${d.id} (max-width: ${width - 1}px) { .flow-${d.id} .hint { display: block; } }`,
      html: `  <section id="${d.id}" aria-labelledby="${d.id}-heading">
    <div class="sec-head">
      <h2 id="${d.id}-heading">${escapeHtml(d.heading)}</h2>
    </div>
    <div class="flow flow-${d.id}">
      <p class="hint">横に動かして見られます</p>
      <div class="flow-scroll">
        <div class="diagram">
${flowRow(d.flow, screens, '          ')}
        </div>
      </div>
    </div>
    <div class="card">
      <h3>手順で見る</h3>
      <ol class="steps">
${flowSteps(d.flow).map((t) => `        <li>${escapeHtml(t)}</li>`).join('\n')}
      </ol>
    </div>
    <ul class="notes">
${d.notes.map((t) => `      <li>${escapeHtml(t)}</li>`).join('\n')}
    </ul>
  </section>`,
    };
  });

  // 見た目の値（色・フォント・文字の大きさ・余白・本文の幅・暗い表示）は、
  // docs/client/reservation-overview.html の <style> から写したもの。共有の CSS ファイルには切り出していない。
  // 説明資料の見た目を変えたときは、ここも手で合わせること（逆に、ここだけを変えて説明資料とずらさない）。
  return `<!doctype html>
<!-- 生成ファイル: tool/design_preview/build.mjs が docs/design/ と画面のつながりの定義（SCREEN_FLOW）から作成。直接編集しないこと。 -->
<html lang="ja">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>画面のつながり（画面遷移図） | 整体院 予約アプリ</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Zen+Kaku+Gothic+New:wght@400;500;700;900&display=swap">
<style>
:root {
  --bg: #f4f6f8;
  --surface: #fdfdfe;
  --ink: #2b3440;
  --muted: #5f6b78;
  --line: #dde3ea;
  --accent: #3466a8;
  --accent-ink: #ffffff;
  --accent-soft: #e4ecf6;
  --font-display: "Zen Kaku Gothic New", "Hiragino Sans", "Yu Gothic", "Noto Sans JP", sans-serif;
  --font-body: "Zen Kaku Gothic New", "Hiragino Sans", "Yu Gothic", "Noto Sans JP", sans-serif;
  --sw: ${s.screen}px;
  --sh: ${height}px;
  --aw: ${s.arrow}px;
  --fork: ${s.fork}px;
  --cap: ${s.caption}px;
  --pad: ${s.pad}px;
}
@media (prefers-color-scheme: dark) {
  :root:not([data-theme="light"]) {
    --bg: #16191e; --surface: #1e232a; --ink: #dfe4ea; --muted: #9aa5b1; --line: #2f3742;
    --accent: #84aee0; --accent-ink: #111823; --accent-soft: #24334a; color-scheme: dark;
  }
}
:root[data-theme="dark"] {
  --bg: #16191e; --surface: #1e232a; --ink: #dfe4ea; --muted: #9aa5b1; --line: #2f3742;
  --accent: #84aee0; --accent-ink: #111823; --accent-soft: #24334a; color-scheme: dark;
}
* { box-sizing: border-box; }
body {
  background: var(--bg); color: var(--ink);
  font-family: var(--font-body); font-size: 16px; line-height: 1.8;
  padding-left: max(16px, env(safe-area-inset-left, 0px));
  padding-right: max(16px, env(safe-area-inset-right, 0px));
  padding-block: 0 64px;
  font-feature-settings: "palt" 1;
}
.wrap { max-width: 1040px; margin: 0 auto; }
h1, h2, h3 { font-family: var(--font-display); text-wrap: balance; line-height: 1.4; margin: 0; }
h1 { font-size: clamp(28px, 5vw, 42px); font-weight: 900; letter-spacing: .02em; }
h2 { font-size: clamp(22px, 3.4vw, 28px); font-weight: 700; }
h3 { font-size: 18px; font-weight: 700; }
p { margin: 0; }
.lead { color: var(--muted); max-width: 40em; }
.eyebrow { font-size: 12px; letter-spacing: .12em; color: var(--accent); font-weight: 700; }
a { color: var(--accent); }
a:focus-visible, button:focus-visible { outline: 3px solid var(--accent); outline-offset: 2px; border-radius: 6px; }
header.hero { padding-block: 56px 32px; display: grid; gap: 20px; }
.back { display: flex; flex-wrap: wrap; gap: 6px 18px; font-size: 14px; }
section { padding-block: 56px 0; display: grid; gap: 24px; scroll-margin-top: 16px; }
.sec-head { display: grid; gap: 10px; }
.card { background: var(--surface); border: 1px solid var(--line); border-radius: 14px; padding: 22px; display: grid; gap: 14px; align-content: start; min-width: 0; }
footer { margin-top: 64px; padding-top: 18px; border-top: 1px solid var(--line); color: var(--muted); font-size: 13px; }

/* 図: 幅が足りないときは並べ替えず、図の部分だけを横にスクロールする（ページ全体は横に動かさない） */
.flow { min-width: 0; display: grid; gap: 8px; }
.hint { display: none; color: var(--muted); font-size: 13px; }
.flow-scroll { overflow-x: auto; padding: var(--pad); margin: calc(var(--pad) * -1); }
.diagram { width: max-content; }
.row { display: flex; align-items: center; }
/* 画面: 説明資料の .shot と同じく、design/screens/ の画面を iframe で埋め込んで縮小する */
.node { position: relative; margin: 0; width: var(--sw); }
.node figcaption { height: var(--cap); line-height: var(--cap); font-size: 14px; font-weight: 700; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.shot { position: relative; width: var(--sw); height: var(--sh); overflow: hidden; border: 1px solid var(--line); border-radius: 12px; background: #FBFDFF; box-shadow: 0 10px 24px -18px rgba(0,0,0,.35); }
.shot iframe { position: absolute; top: 0; left: 0; border: 0; transform-origin: 0 0; transform: scale(calc(${s.screen} / var(--w))); pointer-events: none; }
/* 縮小した画面そのものをリンクにする（iframe は a の中に入れられないので、上に重ねる） */
.open { position: absolute; inset: 0; border-radius: 12px; }
.node:hover .shot { border-color: var(--accent); }
/* 矢印: 言葉は矢印の上に置いて折り返す。線の高さを、縮小した画面の真ん中にそろえる */
.arrow { width: var(--aw); height: calc(var(--cap) + var(--sh)); padding-top: var(--cap); display: grid; grid-template-rows: 1fr auto 1fr; padding-inline: 4px; flex: none; }
.arrow .label { align-self: end; padding-bottom: 4px; font-size: 12px; line-height: 1.4; text-align: center; overflow-wrap: anywhere; }
.arrow .line { position: relative; height: 2px; margin-right: 6px; background: var(--muted); }
.arrow .line::after { content: ""; position: absolute; right: -6px; top: -5px; border-left: 8px solid var(--muted); border-block: 6px solid transparent; }
/* 枝分かれ: 縦線から、それぞれの画面へ矢印を出す */
.branches { position: relative; margin-left: var(--fork); display: grid; }
.branches::before { content: ""; position: absolute; left: calc(var(--fork) * -1); width: var(--fork); top: calc(50% + var(--cap) / 2 - 1px); height: 2px; background: var(--muted); }
.branch { position: relative; display: flex; align-items: center; padding-block: 12px; }
.branch::before { content: ""; position: absolute; left: 0; width: 2px; top: 0; bottom: 0; background: var(--muted); }
.branch:first-child::before { top: calc(50% + var(--cap) / 2 - 1px); }
.branch:last-child::before { bottom: calc(50% - var(--cap) / 2 - 1px); }
.branch > .arrow { padding-left: 0; } /* 縦線から、すき間なく矢印を出す */
.branch > .arrow .label { padding-left: 6px; }
.steps { margin: 0; padding-left: 1.6em; display: grid; gap: 6px; font-size: 15px; }
.notes { margin: 0; padding-left: 1.2em; display: grid; gap: 6px; font-size: 15px; color: var(--muted); }
${diagrams.map((d) => `.flow-${d.id} { container: flow-${d.id} / inline-size; }\n${d.css}`).join('\n')}
</style>
</head>
<body>
<div class="wrap">
  <header class="hero">
    <span class="eyebrow">画面遷移図</span>
    <h1>画面のつながり</h1>
    <p class="lead">お客さんとスタッフが、どのボタンを押してどの画面へ進むかを、画面のデザイン案をつないだ図で示します。画面を押すと、その画面を実物の大きさで開けます。</p>
    <p class="back"><a href="reservation-overview.html">仕様の説明資料へ戻る</a><a href="index.html">資料の一覧へ</a></p>
  </header>
${diagrams.map((d) => d.html).join('\n')}

  <footer>画面はデザイン案で、実際のアプリと細かい点が違うことがあります。</footer>
</div>
</body>
</html>
`;
}

// ---------------------------------------------------------------------------
// 画面遷移図の Markdown 版（docs/screen-flow.md）
// ---------------------------------------------------------------------------

/** 画面の画像の名前（docs/screen-flow/screens/ の中）。capture.mjs も、同じ決まりで名前を付ける。 */
const screenImage = (file, hideTabs) => `${file.replace(/\.dc\.html$/, '')}${hideTabs ? '-notabs' : ''}.png`;

/** docs/screen-flow.md に貼る画像の一覧（docs/screen-flow/ からの相対パス）。 */
function flowImages() {
  const images = new Set();
  const visit = (node) => {
    images.add(`screens/${screenImage(node.screen, node.hideTabs)}`);
    for (const e of node.next ?? []) visit(e.to);
  };
  for (const d of SCREEN_FLOW.diagrams) {
    images.add(`${d.id}.png`);
    visit(d.flow);
  }
  return [...images].sort();
}

/** 図に出てくる画面を、出発点から順に重ねずに並べる（同じ画面でも、下のタブを隠すものは別に数える）。 */
function flowScreens(node, seen = new Map()) {
  const key = screenImage(node.screen, node.hideTabs);
  if (!seen.has(key)) seen.set(key, { file: node.screen, hideTabs: Boolean(node.hideTabs), image: key });
  for (const e of node.next ?? []) flowScreens(e.to, seen);
  return [...seen.values()];
}

/** 図と画面の表に出す画面の名前。下のタブを隠した画面は、そう分かる名前にする。 */
const screenName = (file, hideTabs) => `${SCREEN_FLOW.screens[file]}${hideTabs ? '（下のタブなし）' : ''}`;

/**
 * Mermaid の図。箱は画面、矢印の言葉は HTML 版と同じ（arrowText）。同じ矢印が 2 回出てきたら 1 本にする。
 * 下のタブを隠した画面は、同じデザイン案でも別の画面として、別の箱にする（画像の名前と同じ決まり）。
 */
function flowMermaid(d) {
  const id = (node) => screenImage(node.screen, node.hideTabs).replace(/\.png$/, '').replace(/-/g, '_');
  const quote = (text) => `"${text.replace(/"/g, '#quot;')}"`;
  const nodes = new Map();
  const edges = new Set();
  const visit = (node) => {
    nodes.set(id(node), screenName(node.screen, node.hideTabs));
    for (const e of node.next ?? []) {
      edges.add(`  ${id(node)} -->|${quote(arrowText(e.action))}| ${id(e.to)}`);
      visit(e.to);
    }
  };
  visit(d.flow);
  return [
    '```mermaid',
    'flowchart LR',
    ...[...nodes].map(([key, name]) => `  ${key}[${quote(name)}]`),
    ...edges,
    '```',
  ].join('\n');
}

/** 画面の画像を、4 枚ずつの行の表にする。高さの違う画像を上にそろえるため、Markdown の表ではなく HTML の表にする。 */
function flowGallery(d) {
  const cells = flowScreens(d.flow).map(({ file, hideTabs, image }) => {
    const name = screenName(file, hideTabs);
    return `<td valign="top" align="center">${escapeHtml(name)}<br><img src="screen-flow/screens/${image}" alt="${escapeHtml(name)}の画面" width="180"></td>`;
  });
  const rows = [];
  for (let i = 0; i < cells.length; i += 4) rows.push(`<tr>\n${cells.slice(i, i + 4).join('\n')}\n</tr>`);
  return `<table>\n${rows.join('\n')}\n</table>`;
}

function buildScreenFlowMarkdown() {
  const sections = SCREEN_FLOW.diagrams.map((d) =>
    [
      `## ${d.heading}`,
      '',
      `![${d.heading}の図](screen-flow/${d.id}.png)`,
      '',
      '### つながり',
      '',
      flowMermaid(d),
      '',
      '### 画面',
      '',
      '上の図は、端末の画面の大きさで最初に見えるところだけです。ここでは、スクロールして見る部分も含めた画面の全体を載せています。',
      '',
      flowGallery(d),
      '',
      '### 手順で見る',
      '',
      ...flowSteps(d.flow).map((t, i) => `${i + 1}. ${t}`),
      '',
      '### 補足',
      '',
      ...d.notes.map((t) => `- ${t}`),
    ].join('\n'),
  );
  const excluded = Object.entries(SCREEN_FLOW.excluded).map(
    ([file, reason]) => `| ${file.replace(/\.dc\.html$/, '')} | ${reason} |`,
  );
  return `<!-- 生成ファイル: tool/design_preview/build.mjs が docs/design/ と画面のつながりの定義（SCREEN_FLOW）から作成。直接編集しないこと。画像は tool/design_preview/capture.mjs で撮り直す。 -->

# 画面遷移図

お客さんとスタッフが、どのボタンを押してどの画面へ進むかを、画面のデザイン案で示します。
画面はデザイン案で、実際のアプリと細かい点が違うことがあります。

- 図の画像は、\`docs/client/screen-flow.html\`（clone して手元のブラウザで見る版。Hosting には上げていない）を撮ったものです。
- 「つながり」の図（Mermaid）と「手順で見る」は、画像と同じ定義から作っているので、文字で追えます。
- 直し方は、[README の「デザインを更新する手順」](../README.md#デザインを更新する手順)を見てください。

${sections.join('\n\n')}

## 載せていないデザイン案

| デザイン案 | 理由 |
| --- | --- |
${excluded.join('\n')}
`;
}

/** docs/screen-flow/ の画像の、足りないもの・要らないもの。 */
function checkFlowImages() {
  const expected = flowImages();
  const existing = listFiles(FLOW_IMAGE_DIR).filter((f) => f.endsWith('.png')).sort();
  return {
    missing: expected.filter((f) => !existing.includes(f)),
    extra: existing.filter((f) => !expected.includes(f)),
  };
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
  validateScreenFlow(canvas);
  validatePhoneFrames(screens);
  return { files, flow: buildScreenFlow(screens), flowDoc: buildScreenFlowMarkdown() };
}

function listFiles(dir, base = dir) {
  if (!fs.existsSync(dir)) return [];
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const full = path.join(dir, e.name);
    return e.isDirectory() ? listFiles(full, base) : [path.relative(base, full)];
  });
}

const { files, flow, flowDoc } = build();
const FLOW_REL = path.relative(ROOT, FLOW_FILE);
const FLOW_DOC_REL = path.relative(ROOT, FLOW_DOC_FILE);
const FLOW_IMAGE_REL = path.relative(ROOT, FLOW_IMAGE_DIR);
const images = checkFlowImages();
const printImages = (log) => {
  for (const rel of images.missing) log(`  足りない画像: ${FLOW_IMAGE_REL}/${rel}`);
  for (const rel of images.extra) log(`  要らない画像: ${FLOW_IMAGE_REL}/${rel}`);
};

if (process.argv.includes('--check')) {
  // docs/client/design/ は、中の不要なファイルも検査する。
  // screen-flow.html は 1 ファイルだけを比べる（docs/client/ の直下のほかのファイルは見ない）。
  const existing = listFiles(OUT_DIR).sort();
  const expected = [...files.keys()].sort();
  const stale = expected.filter((rel) => {
    const p = path.join(OUT_DIR, rel);
    return !fs.existsSync(p) || fs.readFileSync(p, 'utf8') !== files.get(rel);
  });
  const extra = existing.filter((rel) => !files.has(rel));
  const flowStale = !fs.existsSync(FLOW_FILE) || fs.readFileSync(FLOW_FILE, 'utf8') !== flow;
  const flowDocStale = !fs.existsSync(FLOW_DOC_FILE) || fs.readFileSync(FLOW_DOC_FILE, 'utf8') !== flowDoc;
  const imagesStale = images.missing.length > 0 || images.extra.length > 0;
  const generatedStale = stale.length || extra.length || flowStale || flowDocStale;
  if (generatedStale || imagesStale) {
    // 画像だけがずれているときは、build.mjs では直らないので、先頭から capture.mjs を案内する
    console.error(
      generatedStale
        ? '生成結果が元データと一致しません。node tool/design_preview/build.mjs で生成し直してください:'
        : '画面遷移図の画像がそろっていません。node tool/design_preview/capture.mjs で撮り直してください:',
    );
    for (const rel of stale) console.error(`  更新が必要: docs/client/design/${rel}`);
    for (const rel of extra) console.error(`  不要なファイル: docs/client/design/${rel}`);
    if (flowStale) console.error(`  更新が必要: ${FLOW_REL}`);
    if (flowDocStale) console.error(`  更新が必要: ${FLOW_DOC_REL}`);
    if (imagesStale) {
      printImages(console.error);
      if (generatedStale) console.error('  画像は、生成し直したあとに node tool/design_preview/capture.mjs で撮り直してください');
    }
    process.exit(1);
  }
  console.log(`docs/client/design/（${files.size} ファイル）・${FLOW_REL}・${FLOW_DOC_REL} は最新で、${FLOW_IMAGE_REL}/ の画像もそろっています（画像の中身は比べていません）`);
} else {
  fs.rmSync(OUT_DIR, { recursive: true, force: true });
  for (const [rel, content] of files) {
    const p = path.join(OUT_DIR, rel);
    fs.mkdirSync(path.dirname(p), { recursive: true });
    fs.writeFileSync(p, content);
  }
  fs.writeFileSync(FLOW_FILE, flow);
  fs.writeFileSync(FLOW_DOC_FILE, flowDoc);
  console.log(`docs/client/design/ に ${files.size} ファイルと、${FLOW_REL}・${FLOW_DOC_REL} を生成しました`);
  console.log(`画像は撮り直していません。デザインやつながりを変えたときは node tool/design_preview/capture.mjs を実行してください`);
  if (images.missing.length || images.extra.length) printImages(console.log);
}
