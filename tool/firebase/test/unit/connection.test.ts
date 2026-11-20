import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { PassThrough } from 'node:stream';
import { test } from 'node:test';

import {
  COMMON_OPTIONS,
  applyTarget,
  confirmProduction,
  describeError,
  openSession,
  parseDefaultProjectId,
  parseScriptArgs,
  requireEmulatorsReachable,
  requireNoServiceAccountKey,
  parseTarget,
  resolveProjectId,
} from '../../src/connection.ts';

test('--target は emulator と production だけを受け付ける', () => {
  assert.equal(parseTarget('emulator'), 'emulator');
  assert.equal(parseTarget('production'), 'production');
  assert.throws(() => parseTarget('staging'), /--target/);
});

test('エミュレータに接続するときは、接続先の環境変数を firebase.json のポートで設定する', () => {
  const env: NodeJS.ProcessEnv = {};

  applyTarget('emulator', env);

  assert.deepEqual(env, {
    FIRESTORE_EMULATOR_HOST: '127.0.0.1:8080',
    FIREBASE_AUTH_EMULATOR_HOST: '127.0.0.1:9099',
  });
});

test('空文字の環境変数は未設定として扱い、エミュレータの接続先で上書きする', () => {
  // Admin SDK は空文字を「エミュレータの指定なし」とみなし、本番に接続してしまう。
  const env: NodeJS.ProcessEnv = {
    FIRESTORE_EMULATOR_HOST: '',
    FIREBASE_AUTH_EMULATOR_HOST: '',
  };

  applyTarget('emulator', env);

  assert.equal(env.FIRESTORE_EMULATOR_HOST, '127.0.0.1:8080');
  assert.equal(env.FIREBASE_AUTH_EMULATOR_HOST, '127.0.0.1:9099');
});

test('すでに設定されたエミュレータの接続先（emulators:exec の中）は変えない', () => {
  const env: NodeJS.ProcessEnv = {
    FIRESTORE_EMULATOR_HOST: 'localhost:18080',
    FIREBASE_AUTH_EMULATOR_HOST: 'localhost:19099',
  };

  applyTarget('emulator', env);

  assert.equal(env.FIRESTORE_EMULATOR_HOST, 'localhost:18080');
  assert.equal(env.FIREBASE_AUTH_EMULATOR_HOST, 'localhost:19099');
});

test('本番に接続するときは、エミュレータの環境変数が 1 つでも残っていれば中止する', () => {
  assert.throws(
    () => applyTarget('production', { FIRESTORE_EMULATOR_HOST: 'x:1' }),
    /FIRESTORE_EMULATOR_HOST/,
  );
  assert.throws(
    () => applyTarget('production', { FIREBASE_AUTH_EMULATOR_HOST: 'x:1' }),
    /FIREBASE_AUTH_EMULATOR_HOST/,
  );
  assert.doesNotThrow(() => applyTarget('production', {}));
});

test('本番の認証情報がサービスアカウントの鍵ファイルなら、接続する前に止める', () => {
  const files: Record<string, string> = {
    '/keys/sa.json': '{"type": "service_account", "private_key": "x"}',
    '/creds/wif.json': '{"type": "external_account"}',
    '/home/me/.config/gcloud/application_default_credentials.json':
      '{"type": "authorized_user"}',
    '/gcloud/application_default_credentials.json': '{"type": "service_account"}',
    '/appdata/gcloud/application_default_credentials.json': '{"type": "service_account"}',
    '/keys/impersonated-from-key.json':
      '{"type": "impersonated_service_account", "source_credentials": {"type": "service_account"}}',
    '/keys/impersonated-from-user.json':
      '{"type": "impersonated_service_account", "source_credentials": {"type": "authorized_user"}}',
    '/broken.json': 'not json',
  };
  const readFile = (path: string): string => {
    const text = files[path];
    if (text === undefined) {
      throw new Error(`ENOENT: ${path}`);
    }
    return text;
  };
  const check = (env: NodeJS.ProcessEnv, platform: NodeJS.Platform = 'darwin') =>
    requireNoServiceAccountKey(env, { readFile, platform });

  // 環境変数が鍵ファイルを指しているとき。
  assert.throws(
    () => check({ GOOGLE_APPLICATION_CREDENTIALS: '/keys/sa.json', HOME: '/home/me' }),
    /鍵ファイル/,
  );
  // gcloud の保存場所（CLOUDSDK_CONFIG）にある認証情報が鍵ファイルのとき。
  assert.throws(() => check({ CLOUDSDK_CONFIG: '/gcloud' }), /鍵ファイル/);
  // Windows では、gcloud の保存場所は APPDATA の下にある。
  assert.throws(() => check({ APPDATA: '/appdata' }, 'win32'), /鍵ファイル/);
  // 鍵ファイルを元にした、なりすまし（impersonation）の認証情報のとき。
  assert.throws(
    () => check({ GOOGLE_APPLICATION_CREDENTIALS: '/keys/impersonated-from-key.json' }),
    /鍵ファイル/,
  );

  // Workload Identity 連携（GitHub Actions）と、gcloud auth application-default login の認証情報は通す。
  assert.doesNotThrow(() =>
    check({ GOOGLE_APPLICATION_CREDENTIALS: '/creds/wif.json', HOME: '/home/me' }),
  );
  assert.doesNotThrow(() => check({ HOME: '/home/me' }));
  // 利用者の認証情報を元にしたなりすまし（--impersonate-service-account で作るもの）は通す。
  assert.doesNotThrow(() =>
    check({ GOOGLE_APPLICATION_CREDENTIALS: '/keys/impersonated-from-user.json' }),
  );
  // 読めない・JSON でないときは、ここでは止めない（Admin SDK が認証のエラーを出す）。
  assert.doesNotThrow(() => check({ GOOGLE_APPLICATION_CREDENTIALS: '/missing.json' }));
  assert.doesNotThrow(() => check({ GOOGLE_APPLICATION_CREDENTIALS: '/broken.json' }));
  // 保存場所が決まらないとき（HOME も APPDATA もない）は、テストを動かしている機械のファイルを見ずに通す
  // （google-auth-library も、このときは gcloud の保存場所を見ない）。
  const strict = (path: string): string => {
    throw new Error(`読んではいけない: ${path}`);
  };
  assert.doesNotThrow(() =>
    requireNoServiceAccountKey({}, { readFile: strict, platform: 'darwin' }),
  );
  assert.doesNotThrow(() => requireNoServiceAccountKey({}, { readFile: strict, platform: 'win32' }));
});

test('.firebaserc に既定のプロジェクトがない・空のときは、エラーにする', () => {
  assert.equal(
    parseDefaultProjectId('{"projects": {"default": " my-project "}}'),
    'my-project',
  );
  for (const text of [
    '{}',
    '{"projects": {}}',
    '{"projects": null}',
    '{"projects": {"default": ""}}',
    '{"projects": {"default": "  "}}',
    '{"projects": {"default": 1}}',
    'null',
  ]) {
    assert.throws(() => parseDefaultProjectId(text), /projects\.default/, text);
  }
});

test('--project の指定がなければ .firebaserc の既定のプロジェクトを使い、空の値はエラーにする', async () => {
  assert.equal(resolveProjectId(undefined), 'flutter-reservation-app-cfe3b');
  assert.equal(resolveProjectId('another-project'), 'another-project');
  assert.equal(resolveProjectId(' another-project \n'), 'another-project');
  assert.throws(() => resolveProjectId(''), /--project/);
  assert.throws(() => resolveProjectId('  '), /--project/);

  // 接続する前に止まる（説明を作る処理も呼ばれない）。
  let described = false;
  await assert.rejects(
    openSession({ target: 'production', project: '', yes: true }, () => {
      described = true;
      return { description: '', context: undefined };
    }),
    /--project/,
  );
  assert.equal(described, false);
});

test('入力を受け付けられない場所では、本番の確認を待たずに、--yes が必要だと伝えて止める', async () => {
  await assert.rejects(
    confirmProduction({
      projectId: 'some-project',
      action: 'x',
      yes: false,
      isInteractive: false,
    }),
    /--yes/,
  );
  await assert.doesNotReject(
    confirmProduction({
      projectId: 'some-project',
      action: 'x',
      yes: true,
      isInteractive: false,
    }),
  );
});

test('確認できない場所で本番を指定したら、接続して操作を調べる前に止める', async () => {
  let prepared = false;
  await assert.rejects(
    openSession(
      { target: 'production', project: 'some-project', yes: false },
      () => {
        prepared = true;
        return { description: '', context: undefined };
      },
      { isInteractive: false },
    ),
    /--yes/,
  );
  assert.equal(prepared, false);
});

/** 確認のプロンプトに `typed` を入力して、入力を終える。 */
function confirmWithInput(typed: string): Promise<void> {
  const input = new PassThrough();
  input.end(typed);
  return confirmProduction({
    projectId: 'some-project',
    action: 'x',
    yes: false,
    isInteractive: true,
    input,
    output: new PassThrough(),
  });
}

test('本番の確認は、プロジェクト ID を入力したときだけ通る', async () => {
  await assert.doesNotReject(confirmWithInput('some-project\n'));
  await assert.rejects(confirmWithInput('other-project\n'), /一致しない/);
});

test('答えの前に入力が終わったら（Ctrl+D など）、待ち続けずに中止する', async () => {
  await assert.rejects(confirmWithInput(''), /入力が終わった/);
});

test('エラーは、メッセージと原因だけを出す。接続できないときは、エミュレータの起動を案内する', () => {
  const plain = describeError(new Error('--project の値が空です。'), false);
  assert.match(plain, /^エラー: --project の値が空です。/);
  assert.doesNotMatch(plain, /\n\s+at /);
  assert.doesNotMatch(plain, /make emulators/);

  const refused = describeError(
    new Error('Error while making request: connect ECONNREFUSED 127.0.0.1:9099.'),
    false,
  );
  assert.match(refused, /make emulators/);

  const wrapped = describeError(
    new Error('作り直しに失敗した', { cause: new Error('元のエラー') }),
    false,
  );
  assert.match(wrapped, /原因: 元のエラー/);

  assert.match(describeError(new Error('x'), true), /\n\s+at /);
});

test('エミュレータに届かないときは、待ち続けずに、起動の方法を案内して止める', async () => {
  // 空いているポートを 1 つ取り、閉じてから使う（何も待ち受けていない接続先になる）。
  // Firestore のエミュレータと同じく、GET / に Ok を返す。
  const server = createServer((_request, response) => response.end('Ok\n'));
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  const address = `127.0.0.1:${(server.address() as AddressInfo).port}`;

  // エミュレータの応答が返る間は通る。
  await assert.doesNotReject(
    requireEmulatorsReachable({ FIRESTORE_EMULATOR_HOST: address }),
  );
  // 待ち受けていても、エミュレータの応答でなければ（別のサーバーなど）止まる。
  await assert.rejects(
    requireEmulatorsReachable({ FIREBASE_AUTH_EMULATOR_HOST: address }),
    /FIREBASE_AUTH_EMULATOR_HOST.*make emulators/,
  );

  server.closeAllConnections();
  await new Promise((resolve) => server.close(resolve));
  const startedAt = Date.now();
  await assert.rejects(
    requireEmulatorsReachable({ FIRESTORE_EMULATOR_HOST: address }),
    /FIRESTORE_EMULATOR_HOST.*make emulators/,
  );
  assert.ok(Date.now() - startedAt < 5000);

  // 接続先の形がおかしいとき（範囲の外のポート番号など）も、同じ案内で止まる。
  for (const invalid of ['localhost:80800', 'localhost:0', 'localhost', 'localhost:abc']) {
    await assert.rejects(
      requireEmulatorsReachable({ FIRESTORE_EMULATOR_HOST: invalid }),
      /make emulators/,
    );
  }
});

test('同じオプションを 2 回書いたときは、後ろの値を使わずにエラーにする', () => {
  const parse = (args: string[]) =>
    parseScriptArgs(COMMON_OPTIONS, { args, allowPositionals: true });

  assert.deepEqual(
    { ...parse(['grant', '--project', 'a', '--yes']).values },
    { target: 'emulator', project: 'a', yes: true },
  );
  assert.throws(() => parse(['--project', 'a', '--project', 'b']), /--project が 2 回/);
  assert.throws(() => parse(['--project=a', '--project', 'b']), /--project が 2 回/);
  assert.throws(
    () => parse(['--target', 'production', '--target', 'emulator']),
    /--target が 2 回/,
  );
  assert.throws(() => parse(['--yes', '--yes']), /--yes が 2 回/);
});

test('エミュレータの接続先が片方だけ設定されているときは、残りを補わずに中止する', () => {
  assert.throws(
    () => applyTarget('emulator', { FIRESTORE_EMULATOR_HOST: '127.0.0.1:8180' }),
    /FIRESTORE_EMULATOR_HOST だけ.*FIREBASE_AUTH_EMULATOR_HOST/,
  );
  assert.throws(
    () => applyTarget('emulator', { FIREBASE_AUTH_EMULATOR_HOST: '127.0.0.1:9198' }),
    /FIREBASE_AUTH_EMULATOR_HOST だけ.*FIRESTORE_EMULATOR_HOST/,
  );
});
