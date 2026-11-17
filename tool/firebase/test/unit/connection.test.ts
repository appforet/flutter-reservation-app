import assert from 'node:assert/strict';
import { test } from 'node:test';

import { applyTarget, parseTarget } from '../../src/connection.ts';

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
