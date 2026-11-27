/// 会員番号の桁数（要件 7）。
const memberNumberDigits = 6;

/// 会員番号を、6 桁に満たないところを 0 で埋めて出す（例: 1 → `000001`、要件 7）。
String formatMemberNumber(int memberNumber) =>
    memberNumber.toString().padLeft(memberNumberDigits, '0');
