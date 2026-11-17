// スタッフの役割の付与・解除。stores/{storeId}/members/{uid} を作る・消す。
//
//   node src/staff_role.mjs grant --uid <uid>        役割を付ける
//   node src/staff_role.mjs grant --email <email>    メールアドレスでアカウントを指定する
//   node src/staff_role.mjs revoke --uid <uid>       役割を外す
//   （--target production・--project <id>・--yes は seed.mjs と同じ）
import { parseArgs } from 'node:util';

import { confirmProduction, connect, defaultProjectId } from './connection.mjs';
import { grantStaffRole, revokeStaffRole } from './staff_role_store.mjs';

const ACTIONS = { grant: '付与', revoke: '解除' };

const { values, positionals } = parseArgs({
  allowPositionals: true,
  options: {
    uid: { type: 'string' },
    email: { type: 'string' },
    target: { type: 'string', default: 'emulator' },
    project: { type: 'string' },
    yes: { type: 'boolean', default: false },
  },
});
const [action] = positionals;
const projectId = values.project ?? defaultProjectId();

try {
  if (positionals.length !== 1 || !(action in ACTIONS)) {
    throw new Error('最初に grant（付与）か revoke（解除）を指定してください。');
  }
  if (Boolean(values.uid) === Boolean(values.email)) {
    throw new Error('--uid か --email のどちらか 1 つを指定してください。');
  }
  const { auth, firestore } = connect({ target: values.target, projectId });
  const uid = values.uid ?? (await auth.getUserByEmail(values.email)).uid;
  if (values.target === 'production') {
    await confirmProduction({
      projectId,
      action: `アカウント ${uid} のスタッフの役割の${ACTIONS[action]}`,
      yes: values.yes,
    });
  }
  if (action === 'grant') {
    await grantStaffRole({ auth, firestore, uid });
  } else {
    await revokeStaffRole({ firestore, uid });
  }
  console.log(
    `スタッフの役割を${ACTIONS[action]}しました（${values.target}: ${projectId}、アカウント: ${uid}）`,
  );
} catch (error) {
  console.error(error);
  process.exitCode = 1;
}
