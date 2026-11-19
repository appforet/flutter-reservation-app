import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

import { SLOT_MINUTES, STORE_ID } from '../../src/constants.ts';
import { MENU_IMAGE_KEYS, MENUS } from '../../src/seed_data.ts';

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

test('メニューの画像の種類（imageKey）が、アプリ（Dart）の値と同じ', () => {
  // #33 要件 19: 5 つの値は Dart・ルール（#12 で作る）・スクリプトで同じ綴りを使う。
  // Dart の列挙型に書いた順に読み取る。書き方そのものを変えたとき（定数に切り出すなど）は、ここも直す。
  const dart = readFileSync(
    new URL('../../../../lib/features/menu/domain/menu_image.dart', import.meta.url),
    'utf8',
  );
  const keys = [...dart.matchAll(/imageKey:\s*'([^']+)'/g)].map((match) => match[1]);
  assert.ok(keys.length > 0, 'menu_image.dart から imageKey を読み取れない');
  assert.deepEqual(keys, [...MENU_IMAGE_KEYS]);
});

test('初期のメニューの画像は、#33 要件 23 のとおり', () => {
  assert.deepEqual(
    MENUS.map((menu) => [menu.name, menu.durationMinutes, menu.imageKey]),
    [
      ['全身整体', 60, 'full_body'],
      ['全身整体', 90, 'full_body'],
      ['肩・首集中ケア', 30, 'shoulder_neck'],
    ],
  );
});
