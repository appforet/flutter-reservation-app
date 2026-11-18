import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

import { SLOT_MINUTES, STORE_ID } from '../../src/constants.ts';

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

test('30 分の単位が、セキュリティルールの値と同じ', () => {
  // 片方だけ変えると、ルールが計算する占有の記録の ID と、スクリプトが入れる ID の刻みがずれる。
  const rules = readFileSync(
    new URL('../../../../firestore.rules', import.meta.url),
    'utf8',
  );
  const match = /function slotMinutes\(\) \{\s*return (\d+);/.exec(rules);
  assert.ok(match, 'firestore.rules から slotMinutes() の値を読み取れない');
  assert.equal(Number(match[1]), SLOT_MINUTES);
});
