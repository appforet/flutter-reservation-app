import { readFileSync } from 'node:fs';

/**
 * 店舗の ID（`stores/{storeId}`）。MVP では固定の 1 件。
 * アプリ側の値（lib/core/store/store_id.dart）と同じにする。
 */
export const STORE_ID = 'demo-store';

/**
 * 占有の記録 1 件ぶんの長さ（分）。予約枠の刻みでもある。
 * Node.js のスクリプトとテストでは、30 分の単位をここにだけ書く
 * （セキュリティルールは firestore.rules の slotMinutes()、Dart は別の定数）。
 */
export const SLOT_MINUTES = 30;

/** 日本時間（Asia/Tokyo）の UTC との差（分）。夏時間はない。 */
export const JST_OFFSET_MINUTES = 9 * 60;

/**
 * デモ用スタッフアカウント。公開前提の値で、アプリにも同じ値を埋め込む。
 * アプリ側のテストから同じファイルを読んで突き合わせられるよう、JSON に分けている。
 *
 * @type {{ uid: string, email: string, password: string, displayName: string }}
 */
export const DEMO_STAFF = Object.freeze(
  JSON.parse(
    readFileSync(
      new URL('../demo_staff_account.json', import.meta.url),
      'utf8',
    ),
  ),
);
