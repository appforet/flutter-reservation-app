import { readFileSync } from 'node:fs';
import { get as httpGet } from 'node:http';
import { join as joinPath } from 'node:path';
import { createInterface } from 'node:readline/promises';
import { type ParseArgsOptionsConfig, parseArgs } from 'node:util';

import { type App, applicationDefault, initializeApp } from 'firebase-admin/app';
import { type Auth, getAuth } from 'firebase-admin/auth';
import { type Firestore, getFirestore } from 'firebase-admin/firestore';

import firebaseConfig from '../../../firebase.json' with { type: 'json' };

const EMULATOR_ENV_NAMES = [
  'FIRESTORE_EMULATOR_HOST',
  'FIREBASE_AUTH_EMULATOR_HOST',
] as const;

export const TARGETS = ['emulator', 'production'] as const;

/** 接続先。`emulator` は手元のエミュレータ、`production` は本物の Firebase プロジェクト。 */
export type Target = (typeof TARGETS)[number];

export interface Connection {
  readonly auth: Auth;
  readonly firestore: Firestore;
}

/**
 * コマンドラインの引数を読む。同じオプションを 2 回書いたときは、エラーにする。
 *
 * `parseArgs` は後ろの値を使い、前の値を黙って捨てる。`--project a --project b` や
 * `--target production --target emulator` が、書いた人の意図と違う接続先に実行されるのを防ぐ。
 */
export function parseScriptArgs<const T extends ParseArgsOptionsConfig>(
  options: T,
  { args, allowPositionals = false }: { args?: string[]; allowPositionals?: boolean } = {},
) {
  const parsed = parseArgs({ args, options, allowPositionals, tokens: true });
  const seen = new Set<string>();
  for (const token of parsed.tokens) {
    if (token.kind !== 'option') {
      continue;
    }
    if (seen.has(token.name)) {
      throw new Error(`--${token.name} が 2 回指定されています。1 回だけ指定してください。`);
    }
    seen.add(token.name);
  }
  return { values: parsed.values, positionals: parsed.positionals };
}

/** どのスクリプトにも共通のコマンドラインのオプション（{@link parseScriptArgs} に渡す）。 */
export const COMMON_OPTIONS = {
  target: { type: 'string', default: 'emulator' },
  project: { type: 'string' },
  yes: { type: 'boolean', default: false },
} as const;

/** スクリプト 1 回の実行ぶんの接続。 */
export interface Session<T> extends Connection {
  readonly target: Target;
  readonly projectId: string;
  /** {@link openSession} の `prepare` が返した値。 */
  readonly context: T;
}

/** これから行う操作。 */
export interface Operation<T> {
  /** 何をするかの説明。本番の確認の表示に使う。 */
  readonly description: string;
  /** 操作に使う値（調べた UID など）。確認のあとで {@link Session.context} として受け取る。 */
  readonly context: T;
}

/**
 * 共通のオプション（{@link COMMON_OPTIONS}）から接続先を決めて、接続する。
 *
 * 本番のときは、接続を返す前に必ず確認を済ませる（{@link confirmProduction}）。
 * 確認を各スクリプトが別に呼ぶ形にすると、呼び忘れても気づけないためである。
 *
 * @param options.isInteractive 入力を受け付けられる端末かどうか（テストで指定する）。
 * @param prepare これから行う操作を決めて返す。操作を決めるのに読み取りが必要なとき
 *   （メールアドレスから UID を調べるなど）のために、接続を受け取る。ここでは書き込まない。
 */
export async function openSession<T>(
  values: { target: string; project?: string | undefined; yes: boolean },
  prepare: (connection: Connection) => Operation<T> | Promise<Operation<T>>,
  { isInteractive = isTerminal() }: { isInteractive?: boolean } = {},
): Promise<Session<T>> {
  const target = parseTarget(values.target);
  const projectId = resolveProjectId(values.project);
  if (target === 'production') {
    // 確認できない場所では必ず中止するので、本番に接続して読みにいく前に止める。
    requireConfirmable({ projectId, yes: values.yes, isInteractive });
    requireNoServiceAccountKey(process.env);
  }
  // Admin SDK は process.env を読むので、接続の前に process.env を整える。
  applyTarget(target, process.env);
  if (target === 'emulator') {
    // 届くかを先に確かめる（接続先の値がおかしいときも、ここで案内して止める）。
    await requireEmulatorsReachable(process.env);
  }
  const connection = connect({ target, projectId });
  const { description, context } = await prepare(connection);
  if (target === 'production') {
    await confirmProduction({
      projectId,
      action: description,
      yes: values.yes,
      isInteractive,
    });
  }
  return { ...connection, target, projectId, context };
}

/**
 * `--project` の値からプロジェクトを決める。指定がなければ `.firebaserc` の既定のプロジェクト。
 *
 * 空の値（`--project "$PROJECT"` で変数が未設定のときなど）はエラーにする。
 * Admin SDK は空のプロジェクト ID を無視して、環境変数や認証情報のプロジェクトに接続するので、
 * 通してしまうと、確認の表示とは別のプロジェクトを書き換える。
 */
export function resolveProjectId(project: string | undefined): string {
  if (project === undefined) {
    return defaultProjectId();
  }
  // 前後の空白は取り除く。付いたままだと、確認で入力した値と一致しない。
  const projectId = project.trim();
  if (projectId === '') {
    throw new Error('--project の値が空です。プロジェクト ID を指定してください。');
  }
  return projectId;
}

/** スクリプトの本体を実行する。失敗したらエラーを表示して、終了コードを 1 にする。 */
export async function runScript(main: () => Promise<void>): Promise<void> {
  try {
    await main();
  } catch (error) {
    console.error(describeError(error, process.env.DEBUG !== undefined));
    process.exitCode = 1;
  }
}

/**
 * エラーを、スクリプトを実行した人に見せる文章にする。
 *
 * 入力の誤りや確認の中止など、読めば対処が分かるものが多いので、ふだんはメッセージだけを出す。
 * 呼び出しの履歴（スタックトレース）は、`verbose` のときだけ付ける。
 */
export function describeError(error: unknown, verbose: boolean): string {
  if (!(error instanceof Error)) {
    return `エラー: ${String(error)}`;
  }
  const lines = [`エラー: ${error.message}`];
  if (error.cause instanceof Error) {
    lines.push(`原因: ${error.cause.message}`);
  }
  if (/ECONNREFUSED/.test(`${error.message} ${String(error.cause ?? '')}`)) {
    lines.push(
      '接続できませんでした。エミュレータに実行するときは、先に別のターミナルで make emulators を起動してください。',
    );
  }
  lines.push(
    verbose
      ? (error.stack ?? '')
      : '（呼び出しの履歴も見るには、環境変数 DEBUG=1 を付けて実行してください）',
  );
  return lines.join('\n');
}

/** `.firebaserc` の既定のプロジェクト。アプリ（firebase_options.dart）の接続先と同じ。 */
export function defaultProjectId(): string {
  // .firebaserc は中身が JSON だが拡張子が違うので、import ではなくファイルとして読む。
  return parseDefaultProjectId(
    readFileSync(new URL('../../../.firebaserc', import.meta.url), 'utf8'),
  );
}

/**
 * `.firebaserc` の中身から、既定のプロジェクトを取り出す。
 *
 * 値がない・空のときはエラーにする（`firebase use --unalias default` のあとなど）。
 * そのまま進むと、Admin SDK が環境変数や認証情報のプロジェクトに切り替えて、別のプロジェクトを書き換える。
 */
export function parseDefaultProjectId(firebasercText: string): string {
  const firebaserc: unknown = JSON.parse(firebasercText);
  const projects: unknown = isRecord(firebaserc) ? firebaserc.projects : undefined;
  const projectId: unknown = isRecord(projects) ? projects.default : undefined;
  if (typeof projectId !== 'string' || projectId.trim() === '') {
    throw new Error(
      '.firebaserc に既定のプロジェクト（projects.default）がありません。--project でプロジェクト ID を指定してください。',
    );
  }
  return projectId.trim();
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null;
}

/** コマンドラインの `--target` の値を確かめる。 */
export function parseTarget(value: string): Target {
  const target = TARGETS.find((candidate) => candidate === value);
  if (!target) {
    throw new Error(
      `--target には ${TARGETS.join(' か ')} を指定してください: ${value}`,
    );
  }
  return target;
}

/**
 * 本番の認証情報が、サービスアカウントの鍵ファイルなら中止する（技術的な決定 14: 鍵ファイルは使わない）。
 *
 * Admin SDK の `applicationDefault()` は、次の順に認証情報を探す。
 * 1. 環境変数 `GOOGLE_APPLICATION_CREDENTIALS` が指すファイル
 * 2. gcloud の保存場所の `application_default_credentials.json`（`gcloud auth application-default login` が作る）
 *
 * GitHub Actions の Workload Identity 連携も 1 の環境変数を使う（`type: external_account` のファイル）ので、
 * 環境変数があることではなく、ファイルの `type` が `service_account` かどうかで判定する。
 * なりすまし（`impersonated_service_account`）は、元の認証情報（`source_credentials`）が鍵ファイルなら止める。
 * ファイルが読めない・JSON でないときは止めない（そのまま Admin SDK が認証のエラーを出す）。
 */
export function requireNoServiceAccountKey(
  env: NodeJS.ProcessEnv,
  {
    readFile = (path: string) => readFileSync(path, 'utf8'),
    platform = process.platform,
  }: { readFile?: (path: string) => string; platform?: NodeJS.Platform } = {},
): void {
  const path = env.GOOGLE_APPLICATION_CREDENTIALS || defaultCredentialsPath(env, platform);
  if (path === undefined) {
    return;
  }
  let credentials: unknown;
  try {
    credentials = JSON.parse(readFile(path));
  } catch {
    return;
  }
  // なりすまし（impersonated_service_account）の認証情報は、元の認証情報（source_credentials）も見る。
  const isKey = (value: unknown): boolean =>
    isRecord(value) &&
    (value.type === 'service_account' ||
      (value.type === 'impersonated_service_account' && isKey(value.source_credentials)));
  if (isKey(credentials)) {
    throw new Error(
      `本番への接続に、サービスアカウントの鍵ファイル（${path}）が使われようとしています。` +
        '鍵ファイルは使いません。手元からは gcloud auth application-default login で認証してください' +
        '（環境変数 GOOGLE_APPLICATION_CREDENTIALS が鍵ファイルを指しているなら、外してください）。',
    );
  }
}

/** gcloud がアプリケーションのデフォルト認証情報を保存する場所（google-auth-library と同じ決め方）。 */
function defaultCredentialsPath(
  env: NodeJS.ProcessEnv,
  platform: NodeJS.Platform,
): string | undefined {
  const fileName = 'application_default_credentials.json';
  if (env.CLOUDSDK_CONFIG) {
    return joinPath(env.CLOUDSDK_CONFIG, fileName);
  }
  if (platform === 'win32') {
    return env.APPDATA ? joinPath(env.APPDATA, 'gcloud', fileName) : undefined;
  }
  // HOME がないときは、google-auth-library も gcloud の保存場所を見ない。
  return env.HOME ? joinPath(env.HOME, '.config', 'gcloud', fileName) : undefined;
}

/**
 * 接続先を決めて、Admin SDK の Auth と Firestore を返す。
 *
 * - `emulator`: 認証は不要。接続先は、先に {@link applyTarget} が環境変数に設定したものを使う。
 * - `production`: アプリケーションのデフォルト認証情報
 *   （`gcloud auth application-default login`、GitHub Actions では Workload Identity 連携）を使う。
 *   サービスアカウントの鍵ファイルは使わない（{@link requireNoServiceAccountKey} で、接続の前に止める）。
 */
function connect({
  target,
  projectId,
}: {
  target: Target;
  projectId: string;
}): Connection {
  const app: App =
    target === 'emulator'
      ? initializeApp({ projectId })
      : initializeApp({ credential: applicationDefault(), projectId });
  return { auth: getAuth(app), firestore: getFirestore(app) };
}

/**
 * 接続先に合わせて、Admin SDK が読む環境変数を整える。
 *
 * Admin SDK は、`FIRESTORE_EMULATOR_HOST`・`FIREBASE_AUTH_EMULATOR_HOST` に値があるときだけ
 * エミュレータに接続する。空文字は「指定なし」とみなされ、本番に接続してしまう。
 *
 * - `emulator`: 両方とも値がなければ（空文字を含む）、`firebase.json` のポートで設定する。
 *   片方だけあるときは中止する。
 *   `firebase emulators:exec` の中ではすでに設定されているので、その値を使う。
 * - `production`: 値が残っていたら中止する。
 */
export function applyTarget(target: Target, env: NodeJS.ProcessEnv): void {
  if (target === 'emulator') {
    // 片方だけ設定されているときに残りを補うと、Firestore と Auth が別々のエミュレータの組
    // （テスト用と開発用など）を向いたまま、リセットが走る。
    const present = EMULATOR_ENV_NAMES.filter((name) => env[name]);
    if (present.length === 1) {
      const missing = EMULATOR_ENV_NAMES.filter((name) => !env[name]);
      throw new Error(
        `環境変数 ${present[0]} だけが設定されています。${missing[0]} も設定するか、両方を外してください` +
          '（両方を外すと、firebase.json のポートに接続します）。',
      );
    }
    const { auth, firestore } = firebaseConfig.emulators;
    env.FIRESTORE_EMULATOR_HOST ||= `127.0.0.1:${firestore.port}`;
    env.FIREBASE_AUTH_EMULATOR_HOST ||= `127.0.0.1:${auth.port}`;
    return;
  }
  const leftover = EMULATOR_ENV_NAMES.filter((name) => env[name]);
  if (leftover.length > 0) {
    throw new Error(
      `本番に接続するときは、環境変数 ${leftover.join('・')} を外してください。`,
    );
  }
}

/**
 * 本番のデータを書き換える前に、プロジェクト ID を入力させて確かめる。
 * `--yes` を付けたとき（GitHub Actions の定期実行など）は確かめない。
 *
 * 確認の表示は、標準エラーに出す。標準出力をファイルに向けても（`> reset.log`）、画面に出る。
 *
 * @param params.isInteractive 入力を受け付けられる端末かどうか。受け付けられない場所
 *   （GitHub Actions、パイプなど）では、入力を待たずにエラーにする。待つと、入力が終わった時点で
 *   Node.js が説明なしに終了する（終了コード 13）。
 */
export async function confirmProduction({
  projectId,
  action,
  yes,
  isInteractive = isTerminal(),
  input = process.stdin,
  output = process.stderr,
}: {
  projectId: string;
  action: string;
  yes: boolean;
  isInteractive?: boolean;
  input?: NodeJS.ReadableStream;
  output?: NodeJS.WritableStream;
}): Promise<void> {
  // openSession は接続の前にも同じ確認をしている。ここでも確かめるのは、この関数だけを呼んでも入力を待ち続けないようにするため。
  requireConfirmable({ projectId, yes, isInteractive });
  if (yes) {
    return;
  }
  const readline = createInterface({ input, output });
  try {
    // 答えの前に入力が終わると（Ctrl+D など）、question() はいつまでも決着しない。
    // そのままだと Node.js が説明なしに終了する（終了コード 13）ので、入力の終わりを中止として扱う。
    const answer = await new Promise<string>((resolve, reject) => {
      readline.once('close', () => {
        // 最後の行と入力の終わりが同時に届いたときに、答えのほうを先に受け取れるよう、少し後に回す。
        setImmediate(() => {
          reject(new Error('入力が終わったので、中止しました。'));
        });
      });
      readline
        .question(
          `本番（${projectId}）で次を行います: ${action}\n続けるには、プロジェクト ID を入力してください: `,
        )
        .then(resolve, reject);
    });
    if (answer.trim() !== projectId) {
      throw new Error('プロジェクト ID が一致しないので、中止しました。');
    }
  } finally {
    readline.close();
  }
}

/** `--yes` もなく、入力も受け付けられない場所（確認のしようがない場所）なら、エラーにする。 */
export function requireConfirmable({
  projectId,
  yes,
  isInteractive = isTerminal(),
}: {
  projectId: string;
  yes: boolean;
  isInteractive?: boolean;
}): void {
  if (!yes && !isInteractive) {
    throw new Error(
      `本番（${projectId}）への実行には確認が必要ですが、入力を受け付けられない場所で実行されています。` +
        '確認を省くには --yes を付けてください。',
    );
  }
}

/** 確認の表示を見て、答えを入力できる端末かどうか（標準入力と標準エラーの両方が端末）。 */
function isTerminal(): boolean {
  return process.stdin.isTTY === true && process.stderr.isTTY === true;
}

/** エミュレータに届くかを確かめるときに、待つ時間の上限（ミリ秒）。 */
const EMULATOR_CONNECT_TIMEOUT_MS = 5000;

/** エミュレータが `GET /` に返す本文。別のサーバーが同じポートで待ち受けているときと区別する。 */
const EMULATOR_RESPONSES: Record<(typeof EMULATOR_ENV_NAMES)[number], RegExp> = {
  FIRESTORE_EMULATOR_HOST: /^Ok\s*$/,
  FIREBASE_AUTH_EMULATOR_HOST: /"authEmulator"/,
};

/**
 * Auth と Firestore のエミュレータに届くかを確かめる。届かなければ、起動の方法を案内して止める。
 *
 * 確かめずに進むと、Firestore のクライアントは届かない接続先へのやり直しを長く続けるので
 * （10 分ほど）、その間、何も表示されない。
 * 同じポートで別のサーバー（ほかの開発サーバーなど）が待ち受けているときも、同じことが起きうるので、
 * 接続できるかだけでなく、エミュレータの応答が返るかを見る。
 */
export async function requireEmulatorsReachable(
  env: NodeJS.ProcessEnv,
): Promise<void> {
  for (const name of EMULATOR_ENV_NAMES) {
    const address = env[name];
    if (address && !(await respondsAs(address, EMULATOR_RESPONSES[name]))) {
      throw new Error(
        `エミュレータ（${name}=${address}）に接続できませんでした。` +
          '先に別のターミナルで make emulators を起動してください。',
      );
    }
  }
}

/** `host:port` の形の接続先が、`GET /` に `expected` に合う本文を返すかどうか。 */
export function respondsAs(
  address: string,
  expected: RegExp,
  timeoutMs = EMULATOR_CONNECT_TIMEOUT_MS,
): Promise<boolean> {
  const separator = address.lastIndexOf(':');
  const host = address.slice(0, separator).replace(/^\[|\]$/g, '');
  const port = Number(address.slice(separator + 1));
  // 範囲の外のポート番号（打ち間違いなど）は、接続を試す前に「届かない」として扱う。
  if (separator < 0 || !Number.isInteger(port) || port < 1 || port > 65535) {
    return Promise.resolve(false);
  }
  return new Promise((resolve) => {
    // fetch は使わない。fetch は一部のポート（6000・6666・10080 など）への接続を拒むので、
    // エミュレータをそのポートで動かしていると、起動中でも届かないことになる。
    const request = httpGet(
      { host, port, path: '/', agent: false, signal: AbortSignal.timeout(timeoutMs) },
      (response) => {
        let body = '';
        response.setEncoding('utf8');
        response.on('data', (chunk: string) => {
          body += chunk;
        });
        response.on('end', () =>
          resolve(response.statusCode === 200 && expected.test(body)),
        );
        // 接続できない・時間切れ・応答の途中で切れた、のどれも「届かない」として扱う。
        response.on('error', () => resolve(false));
      },
    );
    request.on('error', () => resolve(false));
  });
}
