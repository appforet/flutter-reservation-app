// テストは `firebase emulators:exec` の中で実行する（make test-firebase）。
// エミュレータの接続先（FIRESTORE_EMULATOR_HOST など）とプロジェクト（GCLOUD_PROJECT）は、
// emulators:exec が環境変数で渡す。

/**
 * テスト用のプロジェクト。`demo-` で始まる名前は本物のプロジェクトに接続されない。
 * 開発用のエミュレータのデータ（.firebaserc のプロジェクト）とも混ざらない。
 */
export const TEST_PROJECT_ID =
  process.env.GCLOUD_PROJECT ?? 'demo-reservation-app';

if (!TEST_PROJECT_ID.startsWith('demo-')) {
  throw new Error(
    `テストはデータを消すので、demo- で始まるプロジェクトでだけ実行できます: ${TEST_PROJECT_ID}`,
  );
}
if (!process.env.FIRESTORE_EMULATOR_HOST) {
  throw new Error(
    'エミュレータの中で実行してください（リポジトリの直下で make test-firebase）。',
  );
}

/**
 * Auth のエミュレータの接続先。Auth を使うテスト（スクリプトのテスト）の最初に呼ぶ。
 * 起動していなければ、Admin SDK が本物の Auth に接続しにいく前に止める。
 */
export function requireAuthEmulator(): string {
  const host = process.env.FIREBASE_AUTH_EMULATOR_HOST;
  if (!host) {
    throw new Error(
      'Auth のエミュレータが必要です（リポジトリの直下で make test-firebase。make test-rules は Firestore だけを起動します）。',
    );
  }
  return host;
}
