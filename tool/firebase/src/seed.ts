// 初期データの投入・リセット。デモを初期状態に戻す（仕様書の要件 70・71）。
//
//   node src/seed.ts                       手元のエミュレータに実行する
//   node src/seed.ts --target production   本番に実行する（確認あり。--yes で省略）
//   node src/seed.ts --project <id>        プロジェクトを指定する（既定は .firebaserc）
import { parseArgs } from 'node:util';

import { COMMON_OPTIONS, openSession, runScript } from './connection.ts';
import { resetDemoData } from './reset_demo_data.ts';

await runScript(async () => {
  const { values } = parseArgs({ options: COMMON_OPTIONS });
  const session = await openSession(values, () => ({
    description:
      'すべてのアカウント（デモ用スタッフを含む）と店舗のデータを削除し、' +
      'デモ用スタッフアカウントと初期データを作り直す' +
      '（ログイン中のデモ用スタッフも、最大 1 時間以内にログイン画面に戻る）',
    context: undefined,
  }));
  const result = await resetDemoData(session);
  console.log(
    [
      `初期状態に戻しました（${session.target}: ${session.projectId}）`,
      '- デモ用スタッフアカウント: 削除して作り直した',
      `- 削除したほかのアカウント: ${result.deletedAccounts} 件`,
      `- サンプル予約: ${result.sampleReservations} 件`,
    ].join('\n'),
  );
});
