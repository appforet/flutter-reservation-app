#!/usr/bin/env node
// 画面遷移図の画像（docs/2-basic-design/screen-flow/ の PNG）を、ヘッドレスの Chrome で撮り直す。
//
//   node tool/design_preview/build.mjs     先に生成する（docs/2-basic-design/client/ と docs/2-basic-design/screen-flow.md）
//   node tool/design_preview/capture.mjs   そのあとに撮る
//
// 撮るもの（どちらも docs/2-basic-design/client/screen-flow.html から読み取る）:
//   docs/2-basic-design/screen-flow/<図の id>.png              図ごとの全体（画面と矢印）。画面遷移図のページの図の部分を撮る
//   docs/2-basic-design/screen-flow/screens/<画面>.png         画面 1 枚ずつ（幅 390px で、スクロールで隠れる部分も含めた全体）
//   docs/2-basic-design/screen-flow/screens/<画面>-notabs.png  下のタブを隠した画面（SCREEN_FLOW の hideTabs）
// 画像の名前の決まりは build.mjs の screenImage と同じ。docs/2-basic-design/screen-flow/ は丸ごと作り直す。
//
// docs/2-basic-design/client/ を 127.0.0.1 の一時的なサーバーで配って開く（file:// だと、図の中の iframe の読み込みを待てないため）。
// フォントは Google Fonts から読むので、ネットにつながっている必要がある。
// 必要なもの: Node.js 22 以上（WebSocket を使う）と Google Chrome。依存パッケージなし。
// Chrome の場所は CHROME 環境変数で変えられる。

import { spawn } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const CLIENT_DIR = path.join(ROOT, 'docs/2-basic-design/client');
const OUT_DIR = path.join(ROOT, 'docs/2-basic-design/screen-flow');
/**
 * 撮っている途中の画像を置くフォルダ。全部撮れたら OUT_DIR と入れ替える（同じ docs/2-basic-design/ の中なので、名前の変更で済む）。
 * Ctrl+C で止めると finally が走らずに残るので、.gitignore に入れてある。
 */
const WORK_DIR = path.join(ROOT, 'docs/2-basic-design/.screen-flow-capturing');
const CHROME = [
  process.env.CHROME,
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/usr/bin/google-chrome',
  '/usr/bin/chromium',
].find((p) => p && fs.existsSync(p));

/** 画面 1 枚の大きさ（build.mjs の FLOW_VIEWPORT と同じ）。 */
const PHONE = { width: 390, height: 844 };
/** 図の画像は、縮小した画面の文字が読めるように 2 倍で撮る。画面 1 枚は実物の大きさで十分なので 1 倍。 */
const DIAGRAM_SCALE = 2;
/** 図を撮るときの画面の幅。図が横にはみ出しても切れないように、横のスクロールは止めて撮る。 */
const PAGE_WIDTH = 1100;
/** 読み込みとフォントを待つ時間の上限（ミリ秒）。これを過ぎたら、待っていたものの名前を出して止める。 */
const SETTLE_TIMEOUT = 30_000;

if (process.env.CHROME && !fs.existsSync(process.env.CHROME)) {
  throw new Error(`CHROME 環境変数の場所に Chrome がありません: ${process.env.CHROME}`);
}
if (!CHROME) throw new Error('Google Chrome が見つかりません。CHROME 環境変数で場所を指定してください');
if (typeof WebSocket === 'undefined') throw new Error('Node.js 22 以上で実行してください（WebSocket を使います）');

// ---------------------------------------------------------------------------
// docs/2-basic-design/client/ を配る一時的なサーバー
// ---------------------------------------------------------------------------

const TYPES = { '.html': 'text/html; charset=utf-8', '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml', '.css': 'text/css', '.js': 'text/javascript' };

function serve() {
  const server = http.createServer((req, res) => {
    let rel;
    try {
      rel = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    } catch {
      res.writeHead(400).end(); // 壊れた URL（例: /%E0）
      return;
    }
    const file = path.join(CLIENT_DIR, rel.endsWith('/') ? `${rel}index.html` : rel);
    // docs/2-basic-design/client/ の外（名前の頭が同じ docs/2-basic-design/client-x なども）は読ませない
    const inside = path.relative(CLIENT_DIR, file);
    if (inside.startsWith('..') || path.isAbsolute(inside) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) {
      res.writeHead(404).end();
      return;
    }
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(file)] ?? 'application/octet-stream' });
    fs.createReadStream(file).pipe(res);
  });
  return new Promise((resolve) => server.listen(0, '127.0.0.1', () => resolve(server)));
}

// ---------------------------------------------------------------------------
// Chrome DevTools Protocol（依存パッケージを使わずに、WebSocket で直接話す）
// ---------------------------------------------------------------------------

function launchChrome() {
  const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'design-capture-'));
  const chrome = spawn(CHROME, [
    '--headless=new',
    '--remote-debugging-port=0',
    `--user-data-dir=${profile}`,
    '--no-first-run',
    '--no-default-browser-check',
    '--hide-scrollbars',
    '--force-color-profile=srgb',
    'about:blank',
  ]);
  const url = new Promise((resolve, reject) => {
    let log = '';
    chrome.stderr.on('data', (chunk) => {
      log += chunk;
      const m = log.match(/DevTools listening on (ws:\/\/\S+)/);
      if (m) resolve(m[1]);
    });
    chrome.on('exit', (code) => reject(new Error(`Chrome が終了しました（${code}）:\n${log}`)));
    chrome.on('error', (error) => reject(new Error(`Chrome を起動できません（${CHROME}）: ${error.message}`)));
  });
  // Chrome が終わってからでないと、一時的なプロファイルのフォルダに書き込みが残っていて消せない。
  // 起動できなかったとき（'error'）は exit が来ないので、そちらでも終わったことにする。
  let started = true;
  const exited = new Promise((resolve) => {
    chrome.once('exit', resolve);
    chrome.once('error', () => {
      started = false;
      resolve();
    });
  });
  const close = async () => {
    if (started && chrome.exitCode === null) chrome.kill();
    await exited;
    fs.rmSync(profile, { recursive: true, force: true, maxRetries: 3 });
  };
  return { url, close };
}

async function connect(wsUrl) {
  const ws = new WebSocket(wsUrl);
  await new Promise((resolve, reject) => {
    ws.onopen = resolve;
    ws.onerror = reject;
  });
  let nextId = 1;
  const pending = new Map();
  const listeners = new Set();
  ws.onmessage = ({ data }) => {
    const msg = JSON.parse(data);
    if (msg.id && pending.has(msg.id)) {
      const { resolve, reject } = pending.get(msg.id);
      pending.delete(msg.id);
      if (msg.error) reject(new Error(`${msg.error.message}（${msg.error.code}）`));
      else resolve(msg.result);
    } else if (msg.method) {
      for (const l of listeners) l(msg);
    }
  };
  const send = (method, params = {}, sessionId) =>
    new Promise((resolve, reject) => {
      const id = nextId++;
      pending.set(id, { resolve, reject });
      ws.send(JSON.stringify({ id, method, params, sessionId }));
    });
  const waitFor = (method, sessionId) =>
    new Promise((resolve) => {
      const l = (msg) => {
        if (msg.method === method && msg.sessionId === sessionId) {
          listeners.delete(l);
          resolve(msg.params);
        }
      };
      listeners.add(l);
    });
  return { send, waitFor, close: () => ws.close() };
}

/** 新しいタブを開き、そのタブに命令を送る関数を返す。 */
async function openPage(cdp) {
  const { targetId } = await cdp.send('Target.createTarget', { url: 'about:blank' });
  const { sessionId } = await cdp.send('Target.attachToTarget', { targetId, flatten: true });
  const send = (method, params) => cdp.send(method, params, sessionId);
  await send('Page.enable');
  await send('Runtime.enable');
  // 暗い表示の設定の Mac でも、いつも明るい表示で撮る
  await send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: 'light' }] });
  const evaluate = async (expression) => {
    const { result, exceptionDetails } = await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
    if (exceptionDetails) throw new Error(`ページの中で失敗しました: ${exceptionDetails.exception?.description ?? exceptionDetails.text}`);
    return result.value;
  };
  const navigate = async (url) => {
    const loaded = cdp.waitFor('Page.loadEventFired', sessionId);
    await send('Page.navigate', { url });
    await loaded;
  };
  return { send, evaluate, navigate, close: () => cdp.send('Target.closeTarget', { targetId }) };
}

/**
 * ページと、その中の iframe（画面遷移図の縮小した画面）が、すべて読み込まれてフォントもそろうまで待つ。
 * iframe は loading="lazy" で、画面の外にあると読み込まれないことがあるので、先に eager にする。
 * SETTLE_TIMEOUT を過ぎたら、読み込まれていない iframe の名前を出して止める（何も出さずに止まったままにしない）。
 */
const SETTLED = `(async () => {
  const frames = [...document.querySelectorAll('iframe')];
  for (const f of frames) f.loading = 'eager';
  const loaded = (f) => f.contentDocument && f.contentDocument.readyState === 'complete' && f.contentDocument.URL !== 'about:blank';
  const settle = async () => {
    await Promise.all(frames.map((f) => loaded(f) ? null : new Promise((r) => f.addEventListener('load', r, { once: true }))));
    const docs = [document, ...frames.map((f) => f.contentDocument)];
    await Promise.all(docs.map((d) => d.fonts.ready));
    await Promise.all(docs.flatMap((d) => [...d.images].map((i) => i.complete ? null : new Promise((r) => { i.onload = i.onerror = r; }))));
    await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
  };
  let timer;
  const timeout = new Promise((_, reject) => timer = setTimeout(() => {
    const waiting = frames.filter((f) => !loaded(f)).map((f) => f.getAttribute('src'));
    reject(new Error('${SETTLE_TIMEOUT / 1000} 秒待っても読み込みが終わりません' + (waiting.length ? '（読み込まれていない画面: ' + waiting.join(', ') + '）' : '（フォントか画像を待っています）')));
  }, ${SETTLE_TIMEOUT}));
  try {
    await Promise.race([settle(), timeout]);
  } finally {
    clearTimeout(timer); // 先に読み込みが終わったら、時間切れの失敗をページに残さない
  }
  return frames.length;
})()`;

async function screenshot(page, clip) {
  const { data } = await page.send('Page.captureScreenshot', { format: 'png', clip, captureBeyondViewport: true });
  return Buffer.from(data, 'base64');
}

// ---------------------------------------------------------------------------

async function main() {
  const flowHtml = fs.readFileSync(path.join(CLIENT_DIR, 'screen-flow.html'), 'utf8');
  const diagrams = [...flowHtml.matchAll(/<div class="flow flow-([\w-]+)">/g)].map((m) => m[1]);
  // 図の中の画面: src="design/screens/Home.html#phone" や "#phone-notabs"
  const shots = [...new Set([...flowHtml.matchAll(/<iframe src="(design\/screens\/[\w-]+\.html#phone(?:-notabs)?)"/g)].map((m) => m[1]))];
  if (!diagrams.length || !shots.length) throw new Error('docs/2-basic-design/client/screen-flow.html から図と画面を読み取れません。先に build.mjs で生成してください');

  const server = await serve();
  const base = `http://127.0.0.1:${server.address().port}`;
  const chrome = launchChrome();
  let cdp;
  try {
    cdp = await connect(await chrome.url);
    // 一時フォルダに撮り、全部撮れてから入れ替える（途中で失敗しても、今の画像を消したままにしない）
    fs.rmSync(WORK_DIR, { recursive: true, force: true });
    fs.mkdirSync(path.join(WORK_DIR, 'screens'), { recursive: true });

    // 画面 1 枚ずつ。図の中の画面は端末の大きさで切れるので、こちらはスクロールで隠れる部分も含めた全体を撮る。
    // 印（#phone）を付けずに開き、外枠の高さを外して中身を最後まで描く。下のタブを隠す画面は、notabs だけを付ける。
    const page = await openPage(cdp);
    for (const src of shots) {
      const [file, hash] = src.replace('design/screens/', '').split('#');
      const notabs = hash === 'phone-notabs';
      const name = `${file.replace(/\.html$/, '')}${notabs ? '-notabs' : ''}.png`;
      await page.send('Emulation.setDeviceMetricsOverride', { ...PHONE, deviceScaleFactor: 1, mobile: false });
      await page.navigate(`${base}/design/screens/${file}`);
      if (notabs) await page.evaluate(`document.documentElement.classList.add('notabs')`);
      // デザイン案の画面の高さ（canvas.json の h）より中身が長い画面もある（例: お店）。外枠の高さを外し、
      // スクロールする中身を伸ばして、最後まで見えるようにする。下のタブは、中身の下に続けて出る。
      await page.evaluate(`(() => {
        const s = document.createElement('style');
        // 中身が短い画面は、デザイン案の高さのまま（下に寄せたボタンなどの位置を変えない）。min-height で残す
        const frame = document.body.firstElementChild;
        s.textContent = 'body > :first-child { height: auto !important; min-height: ' + frame.offsetHeight + 'px; } body > :first-child > [style*="overflow-y:auto"] { flex: 1 0 auto !important; overflow: visible !important; }';
        document.head.append(s);
      })()`);
      // フォントが届くと文字の折り返しが変わって高さも変わるので、そろうのを待ってから測る
      await page.evaluate(SETTLED);
      const height = await page.evaluate('Math.ceil(document.body.firstElementChild.getBoundingClientRect().height)');
      await page.send('Emulation.setDeviceMetricsOverride', { width: PHONE.width, height, deviceScaleFactor: 1, mobile: false });
      await page.evaluate(SETTLED);
      fs.writeFileSync(path.join(WORK_DIR, 'screens', name), await screenshot(page, { x: 0, y: 0, width: PHONE.width, height, scale: 1 }));
      console.log(`  screens/${name}（高さ ${height}px）`);
    }

    // 図ごとの全体（横のスクロールを止めて、はみ出した図も切らずに撮る）
    await page.send('Emulation.setDeviceMetricsOverride', { width: PAGE_WIDTH, height: PHONE.height, deviceScaleFactor: DIAGRAM_SCALE, mobile: false });
    await page.navigate(`${base}/screen-flow.html`);
    await page.evaluate(`(() => {
      const s = document.createElement('style');
      s.textContent = '.flow-scroll { overflow: visible !important; } .hint { display: none !important; }';
      document.head.append(s);
    })()`);
    const height = await page.evaluate('document.documentElement.scrollHeight');
    await page.send('Emulation.setDeviceMetricsOverride', { width: PAGE_WIDTH, height, deviceScaleFactor: DIAGRAM_SCALE, mobile: false });
    await page.evaluate(SETTLED);
    const pad = 8;
    for (const id of diagrams) {
      const box = await page.evaluate(`(() => {
        const r = document.querySelector('.flow-${id} .diagram').getBoundingClientRect();
        return { x: r.left + scrollX, y: r.top + scrollY, width: r.width, height: r.height };
      })()`);
      const clip = { x: box.x - pad, y: box.y - pad, width: Math.ceil(box.width + pad * 2), height: Math.ceil(box.height + pad * 2), scale: 1 };
      fs.writeFileSync(path.join(WORK_DIR, `${id}.png`), await screenshot(page, clip));
      console.log(`  ${id}.png`);
    }
    await page.close();
    fs.rmSync(OUT_DIR, { recursive: true, force: true });
    fs.renameSync(WORK_DIR, OUT_DIR);
    console.log(`docs/2-basic-design/screen-flow/ に、図 ${diagrams.length} 枚と画面 ${shots.length} 枚を撮りました`);
  } finally {
    fs.rmSync(WORK_DIR, { recursive: true, force: true });
    cdp?.close();
    await chrome.close();
    server.close();
  }
}

await main();
