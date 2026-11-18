import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

import { STORE_ID } from '../../src/constants.ts';

test('店舗の ID が、アプリ（Dart）の値と同じ', () => {
  // アプリとスクリプトが別の店舗を見ないよう、Dart 側に書いた値と突き合わせる。
  const dart = readFileSync(
    new URL('../../../../lib/core/store/store_id.dart', import.meta.url),
    'utf8',
  );
  const match = /String storeId\(Ref ref\) => '([^']+)';/.exec(dart);
  assert.ok(match, 'store_id.dart から店舗の ID を読み取れない');
  assert.equal(match[1], STORE_ID);
});
