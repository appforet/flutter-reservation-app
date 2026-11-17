import { readFileSync } from 'node:fs';
import { createInterface } from 'node:readline/promises';

import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';

const REPO_ROOT = new URL('../../../', import.meta.url);
const EMULATOR_ENV_NAMES = [
  'FIRESTORE_EMULATOR_HOST',
  'FIREBASE_AUTH_EMULATOR_HOST',
];

export const TARGETS = Object.freeze(['emulator', 'production']);

function readRepoJson(name) {
  return JSON.parse(readFileSync(new URL(name, REPO_ROOT), 'utf8'));
}

/** `.firebaserc` の既定のプロジェクト。アプリ（firebase_options.dart）の接続先と同じ。 */
export function defaultProjectId() {
  return readRepoJson('.firebaserc').projects.default;
}

/**
 * 接続先を決めて、Admin SDK の Auth と Firestore を返す。
 *
 * - `emulator`: 手元のエミュレータ。認証は不要。ポートは `firebase.json` から読む。
 * - `production`: 本物の Firebase プロジェクト。アプリケーションのデフォルト認証情報
 *   （`gcloud auth application-default login`、GitHub Actions では Workload Identity 連携）を使う。
 *   サービスアカウントの鍵ファイルは使わない。
 *
 * @param {object} params
 * @param {'emulator' | 'production'} params.target
 * @param {string} params.projectId
 * @param {NodeJS.ProcessEnv} [params.env]
 */
export function connect({ target, projectId, env = process.env }) {
  if (!TARGETS.includes(target)) {
    throw new Error(
      `--target には ${TARGETS.join(' か ')} を指定してください: ${target}`,
    );
  }
  let app;
  if (target === 'emulator') {
    // Admin SDK は、この環境変数があるときだけエミュレータに接続する。
    // `firebase emulators:exec` の中ではすでに設定されているので、その値を使う。
    const { auth, firestore } = readRepoJson('firebase.json').emulators;
    env.FIRESTORE_EMULATOR_HOST ??= `127.0.0.1:${firestore.port}`;
    env.FIREBASE_AUTH_EMULATOR_HOST ??= `127.0.0.1:${auth.port}`;
    app = initializeApp({ projectId });
  } else {
    const leftover = EMULATOR_ENV_NAMES.filter((name) => env[name]);
    if (leftover.length > 0) {
      throw new Error(
        `本番に接続するときは、環境変数 ${leftover.join('・')} を外してください。`,
      );
    }
    app = initializeApp({ credential: applicationDefault(), projectId });
  }
  return { auth: getAuth(app), firestore: getFirestore(app) };
}

/**
 * 本番のデータを書き換える前に、プロジェクト ID を入力させて確かめる。
 * `--yes` を付けたとき（GitHub Actions の定期実行など）は確かめない。
 */
export async function confirmProduction({ projectId, action, yes }) {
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
