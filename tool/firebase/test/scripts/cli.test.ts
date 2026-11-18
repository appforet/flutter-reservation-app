// スクリプトの入口（seed.ts・staff_role.ts）を、実際にコマンドとして実行する。
// 引数の解釈や、接続から結果の表示までのつながりが壊れたら、ここで気づく。
import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { before, describe, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

import { initializeApp } from 'firebase-admin/app';
import { type Auth, getAuth } from 'firebase-admin/auth';
import { type Firestore, getFirestore } from 'firebase-admin/firestore';

import { DEMO_STAFF, STORE_ID } from '../../src/constants.ts';
import {
  TEST_PROJECT_ID,
  requireAuthEmulator,
} from '../../test_support/emulator_project.ts';

requireAuthEmulator();

const TOOL_DIR = fileURLToPath(new URL('../..', import.meta.url));

interface Result {
  readonly code: number;
  readonly stdout: string;
  readonly stderr: string;
}

/** `node src/<script> <args> --project <テスト用のプロジェクト>` を実行する。 */
async function run(script: string, args: string[]): Promise<Result> {
  try {
    const { stdout, stderr } = await promisify(execFile)(
      process.execPath,
      [`src/${script}`, ...args, '--project', TEST_PROJECT_ID],
      // スクリプトが待ち続けたときに、ジョブ全体ではなく、このテストの失敗として終わらせる。
      { cwd: TOOL_DIR, timeout: 30_000 },
    );
    return { code: 0, stdout, stderr };
  } catch (error) {
    const failed = error as { code: number; stdout: string; stderr: string };
    return { code: failed.code, stdout: failed.stdout, stderr: failed.stderr };
  }
}

let auth: Auth;
let firestore: Firestore;

before(() => {
  const app = initializeApp({ projectId: TEST_PROJECT_ID }, 'cli-test');
  auth = getAuth(app);
  firestore = getFirestore(app);
});

describe('スクリプトをコマンドとして実行する', () => {
  test('seed.ts: 初期状態に戻して、結果を表示する', async () => {
    const result = await run('seed.ts', []);

    assert.equal(result.code, 0, result.stderr);
    assert.match(result.stdout, /初期状態に戻しました/);
    assert.match(result.stdout, /サンプル予約: 4 件/);
    assert.equal((await auth.getUser(DEMO_STAFF.uid)).email, DEMO_STAFF.email);
  });

  test('seed.ts: --target の値が違えば、何もせずにエラーで終わる', async () => {
    const result = await run('seed.ts', ['--target', 'staging']);

    assert.equal(result.code, 1);
    assert.match(result.stderr, /--target/);
  });

  test('staff_role.ts: メールアドレスで指定して付与し、UID で指定して解除する', async () => {
    const { uid } = await auth.createUser({
      email: 'cli-staff@example.com',
      password: 'secret1',
    });
    const member = firestore.doc(`stores/${STORE_ID}/members/${uid}`);

    const granted = await run('staff_role.ts', [
      'grant',
      '--email',
      'cli-staff@example.com',
    ]);
    assert.equal(granted.code, 0, granted.stderr);
    assert.match(granted.stdout, new RegExp(`付与しました.*${uid}`));
    assert.deepEqual((await member.get()).data(), { role: 'staff' });

    const revoked = await run('staff_role.ts', ['revoke', '--uid', uid]);
    assert.equal(revoked.code, 0, revoked.stderr);
    assert.equal((await member.get()).exists, false);
  });

  test('staff_role.ts: 引数が足りない・多すぎるときは、何もせずにエラーで終わる', async () => {
    const memberIds = async () =>
      (
        await firestore.collection(`stores/${STORE_ID}/members`).listDocuments()
      ).map((member) => member.id);
    const before = await memberIds();

    for (const args of [
      [],
      ['grant'],
      ['grant', '--uid', ''],
      ['grant', '--uid', 'a', '--email', 'a@example.com'],
      ['promote', '--uid', 'a'],
      ['grant', 'extra', '--uid', 'a'],
    ]) {
      const result = await run('staff_role.ts', args);
      assert.equal(result.code, 1, `引数: ${args.join(' ')}`);
      assert.match(result.stderr, /grant|--uid/);
    }
    assert.deepEqual(await memberIds(), before);
  });
});
