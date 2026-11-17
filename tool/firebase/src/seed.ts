// 初期データの投入・リセット。デモを初期状態に戻す（仕様書の要件 70・71）。
//
//   node src/seed.ts                       手元のエミュレータに実行する
//   node src/seed.ts --target production   本番に実行する（確認あり。--yes で省略）
//   node src/seed.ts --project <id>        プロジェクトを指定する（既定は .firebaserc）
import { parseArgs } from 'node:util';

import {
  confirmProduction,
  connect,
  defaultProjectId,
  parseTarget,
} from './connection.ts';
import { resetDemoData } from './reset_demo_data.ts';

const { values } = parseArgs({
  options: {
    target: { type: 'string', default: 'emulator' },
    project: { type: 'string' },
    yes: { type: 'boolean', default: false },
  },
});
const projectId = values.project ?? defaultProjectId();

try {
  const target = parseTarget(values.target);
  const { auth, firestore } = connect({ target, projectId });
  if (target === 'production') {
    await confirmProduction({
      projectId,
      action:
        'デモ用スタッフ以外のアカウントと店舗のデータをすべて削除し、初期データを入れ直す',
      yes: values.yes,
    });
  }
  const result = await resetDemoData({ auth, firestore });
  console.log(
    [
      `初期状態に戻しました（${target}: ${projectId}）`,
      `- 削除したアカウント: ${result.deletedAccounts} 件`,
      `- デモ用スタッフアカウント: ${result.staffAccount === 'created' ? '作り直した' : '初期値に戻した'}`,
      `- サンプル予約: ${result.sampleReservations} 件`,
    ].join('\n'),
  );
} catch (error) {
  console.error(error);
  process.exitCode = 1;
}
