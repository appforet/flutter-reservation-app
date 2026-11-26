import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

import { SLOT_MINUTES, STORE_ID } from '../../src/constants.ts';
import { MENUS } from '../../src/seed_data.ts';

test('店舗の ID が、アプリ（Dart）の値と同じ', () => {
  // アプリとスクリプトが別の店舗を見ないよう、Dart 側に書いた値と突き合わせる。
  // 改行や空白の違いは受け付ける。書き方そのものを変えたとき（定数に切り出すなど）は、ここも直す。
  const dart = readFileSync(
    new URL('../../../../lib/core/store/store_id.dart', import.meta.url),
    'utf8',
  );
  const match = /\bstoreId\(Ref ref\)\s*=>\s*'([^']+)'/.exec(dart);
  assert.ok(match, 'store_id.dart から店舗の ID を読み取れない');
  assert.equal(match[1], STORE_ID);
});

test('30 分の単位が、セキュリティルールの値と同じ', () => {
  // 片方だけ変えると、ルールが計算する占有の記録の ID と、スクリプトが入れる ID の刻みがずれる。
  const rules = readFileSync(
    new URL('../../../../firestore.rules', import.meta.url),
    'utf8',
  );
  const match = /function slotMinutes\(\)\s*\{\s*return\s+(\d+)\s*;/.exec(rules);
  assert.ok(match, 'firestore.rules から slotMinutes() の値を読み取れない');
  assert.equal(Number(match[1]), SLOT_MINUTES);
});

test('初期のメニューの所要時間は、30 分の単位の倍数', () => {
  for (const menu of MENUS) {
    assert.ok(menu.durationMinutes > 0, menu.name);
    assert.equal(menu.durationMinutes % SLOT_MINUTES, 0, menu.name);
  }
});

test('メニューの所要時間の選択肢と名前の最大の長さが、アプリ（Dart）とセキュリティルールで同じ', () => {
  // アプリとルールで違うと、画面で選べる値の保存が拒否される（要件 54）。
  const dart = readFileSync(
    new URL('../../../../lib/features/menu/domain/menu_input.dart', import.meta.url),
    'utf8',
  );
  const rules = readRules();
  const dartDurations = /const menuDurationOptions = \[([^\]]*)\]/.exec(dart);
  const rulesDurations = /data\.durationMinutes in \[([^\]]*)\]/.exec(rules);
  assert.ok(dartDurations, 'menu_input.dart から menuDurationOptions を読み取れない');
  assert.ok(rulesDurations, 'firestore.rules から所要時間の選択肢を読み取れない');
  assert.deepEqual(numbersIn(rulesDurations[1] ?? ''), numbersIn(dartDurations[1] ?? ''));

  const dartMax = /const menuNameMaxLength = (\d+);/.exec(dart);
  const rulesMax = /isText\(data\.name, (\d+)\)/.exec(rules);
  assert.ok(dartMax, 'menu_input.dart から menuNameMaxLength を読み取れない');
  assert.ok(rulesMax, 'firestore.rules からメニューの名前の長さを読み取れない');
  assert.equal(Number(rulesMax[1]), Number(dartMax[1]));
});

function readRules(): string {
  return readFileSync(new URL('../../../../firestore.rules', import.meta.url), 'utf8');
}

function numbersIn(list: string): number[] {
  return list.split(',').map((item) => Number(item.trim())).filter((n) => !Number.isNaN(n));
}
