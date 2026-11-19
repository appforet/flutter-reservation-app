/// 予約枠の刻みで、占有の記録 1 件ぶんの長さ（分）（技術的な決定 3）。
///
/// アプリ（Dart）では、30 分の単位をここにだけ書く（セキュリティルールは `firestore.rules` の
/// `slotMinutes()`、Node.js のスクリプトは `tool/firebase/src/constants.ts` の
/// `SLOT_MINUTES`）。
const slotMinutes = 30;
