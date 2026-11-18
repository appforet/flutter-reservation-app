// スタッフの役割の付与・解除。stores/{storeId}/members/{uid} を作る・消す。
//
//   node src/staff_role.ts grant --uid <uid>        役割を付ける
//   node src/staff_role.ts grant --email <email>    メールアドレスでアカウントを指定する
//   node src/staff_role.ts revoke --uid <uid>       役割を外す
//   （--target production・--project <id>・--yes は seed.ts と同じ）
import { parseArgs } from 'node:util';

import { COMMON_OPTIONS, openSession, runScript } from './connection.ts';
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

await runScript(async () => {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      ...COMMON_OPTIONS,
      uid: { type: 'string' },
      email: { type: 'string' },
    },
  });
  const action = parseAction(positionals);
  const account = parseAccount(values);
  const session = await openSession(values, async ({ auth }) => {
    const uid =
      'uid' in account
        ? account.uid
        : (await auth.getUserByEmail(account.email)).uid;
    return {
      description: `アカウント ${uid} のスタッフの役割の${ACTION_LABELS[action]}`,
      context: { uid },
    };
  });
  const { auth, firestore } = session;
  const { uid } = session.context;
  if (action === 'grant') {
    await grantStaffRole({ auth, firestore, uid });
  } else {
    await revokeStaffRole({ firestore, uid });
  }
  console.log(
    `スタッフの役割を${ACTION_LABELS[action]}しました（${session.target}: ${session.projectId}、アカウント: ${uid}）`,
  );
});
