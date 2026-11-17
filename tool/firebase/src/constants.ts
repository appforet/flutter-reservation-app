import demoStaffAccount from '../demo_staff_account.json' with { type: 'json' };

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

export interface DemoStaffAccount {
  readonly uid: string;
  readonly email: string;
  readonly password: string;
  readonly displayName: string;
}

/**
 * デモ用スタッフアカウント。公開前提の値で、アプリにも同じ値を埋め込む。
 * アプリ側のテストから同じファイルを読んで突き合わせられるよう、JSON に分けている。
 */
export const DEMO_STAFF: DemoStaffAccount = Object.freeze(demoStaffAccount);
