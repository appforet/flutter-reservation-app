// スタッフの役割の付与・解除。stores/{storeId}/members/{uid} を作る・消す。
//
//   node src/staff_role.ts grant --uid <uid>        役割を付ける
//   node src/staff_role.ts grant --email <email>    メールアドレスでアカウントを指定する
//   node src/staff_role.ts revoke --uid <uid>       役割を外す
//   （--target production・--project <id>・--yes は seed.ts と同じ）
import { parseArgs } from 'node:util';

import {
  confirmProduction,
  connect,
  defaultProjectId,
  parseTarget,
} from './connection.ts';
import { grantStaffRole, revokeStaffRole } from './staff_role_store.ts';

const ACTION_LABELS = { grant: '付与', revoke: '解除' } as const;
type Action = keyof typeof ACTION_LABELS;

function parseAction(positionals: string[]): Action {
  const [value, ...rest] = positionals;
  if (rest.length === 0 && (value === 'grant' || value === 'revoke')) {
    return value;
  }
  throw new Error('最初に grant（付与）か revoke（解除）を指定してください。');
}

/** `--uid` か `--email` のどちらか 1 つだけが、空でない値で指定されていることを確かめる。 */
function parseAccount({
  uid,
  email,
}: {
  uid?: string;
  email?: string;
}): { uid: string } | { email: string } {
  if (uid && email === undefined) {
    return { uid };
  }
  if (email && uid === undefined) {
    return { email };
  }
  throw new Error('--uid か --email のどちらか 1 つを指定してください。');
}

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
const projectId = values.project ?? defaultProjectId();

try {
  const action = parseAction(positionals);
  const account = parseAccount(values);
  const target = parseTarget(values.target);
  const { auth, firestore } = connect({ target, projectId });
  const uid =
    'uid' in account
      ? account.uid
      : (await auth.getUserByEmail(account.email)).uid;
  if (target === 'production') {
    await confirmProduction({
      projectId,
      action: `アカウント ${uid} のスタッフの役割の${ACTION_LABELS[action]}`,
      yes: values.yes,
    });
  }
  if (action === 'grant') {
    await grantStaffRole({ auth, firestore, uid });
  } else {
    await revokeStaffRole({ firestore, uid });
  }
  console.log(
    `スタッフの役割を${ACTION_LABELS[action]}しました（${target}: ${projectId}、アカウント: ${uid}）`,
  );
} catch (error) {
  console.error(error);
  process.exitCode = 1;
}
