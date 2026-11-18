import { readFileSync } from 'node:fs';
import { createInterface } from 'node:readline/promises';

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

/** どのスクリプトにも共通のコマンドラインのオプション（`parseArgs` に渡す）。 */
export const COMMON_OPTIONS = {
  target: { type: 'string', default: 'emulator' },
  project: { type: 'string' },
  yes: { type: 'boolean', default: false },
} as const;

/** スクリプト 1 回の実行ぶんの接続。 */
export interface Session extends Connection {
  readonly target: Target;
  readonly projectId: string;
  /**
   * データを書き換える前に呼ぶ。本番のときだけ、`action`（何をするか）を示して確かめる
   * （{@link confirmProduction}）。エミュレータのときは何もしない。
   */
  confirm(action: string): Promise<void>;
}

/**
 * 共通のオプション（{@link COMMON_OPTIONS}）から接続先を決めて、接続する。
 * 本番の確認の条件をここにだけ書くので、スクリプトごとに食い違わない。
 */
export function openSession(values: {
  target: string;
  project?: string | undefined;
  yes: boolean;
}): Session {
  const target = parseTarget(values.target);
  const projectId = values.project ?? defaultProjectId();
  return {
    ...connect({ target, projectId }),
    target,
    projectId,
    async confirm(action) {
      if (target === 'production') {
        await confirmProduction({ projectId, action, yes: values.yes });
      }
    },
  };
}

/** スクリプトの本体を実行する。失敗したらエラーを表示して、終了コードを 1 にする。 */
export async function runScript(main: () => Promise<void>): Promise<void> {
  try {
    await main();
  } catch (error) {
    console.error(error);
    process.exitCode = 1;
  }
}

/** `.firebaserc` の既定のプロジェクト。アプリ（firebase_options.dart）の接続先と同じ。 */
export function defaultProjectId(): string {
  // .firebaserc は中身が JSON だが拡張子が違うので、import ではなくファイルとして読む。
  const firebaserc: { projects: { default: string } } = JSON.parse(
    readFileSync(new URL('../../../.firebaserc', import.meta.url), 'utf8'),
  );
  return firebaserc.projects.default;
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
 * 接続先を決めて、Admin SDK の Auth と Firestore を返す。
 *
 * - `emulator`: 認証は不要。ポートは `firebase.json` から読む。
 * - `production`: アプリケーションのデフォルト認証情報
 *   （`gcloud auth application-default login`、GitHub Actions では Workload Identity 連携）を使う。
 *   サービスアカウントの鍵ファイルは使わない。
 */
export function connect({
  target,
  projectId,
}: {
  target: Target;
  projectId: string;
}): Connection {
  // Admin SDK は process.env を読むので、ここでも必ず process.env を使う。
  applyTarget(target, process.env);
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
 * - `emulator`: 値がなければ（空文字を含む）、`firebase.json` のポートで設定する。
 *   `firebase emulators:exec` の中ではすでに設定されているので、その値を使う。
 * - `production`: 値が残っていたら中止する。
 */
export function applyTarget(target: Target, env: NodeJS.ProcessEnv): void {
  if (target === 'emulator') {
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
 */
export async function confirmProduction({
  projectId,
  action,
  yes,
}: {
  projectId: string;
  action: string;
  yes: boolean;
}): Promise<void> {
  if (yes) {
    return;
  }
  const readline = createInterface({
    input: process.stdin,
    output: process.stdout,
  });
  try {
    const answer = await readline.question(
      `本番（${projectId}）で次を行います: ${action}\n続けるには、プロジェクト ID を入力してください: `,
    );
    if (answer.trim() !== projectId) {
      throw new Error('プロジェクト ID が一致しないので、中止しました。');
    }
  } finally {
    readline.close();
  }
}
