/// デモ用スタッフアカウント（要件 8・11）。
///
/// 公開前提の値としてアプリに埋め込む（技術的な決定 15）。開発者用のスクリプトの
/// `tool/firebase/demo_staff_account.json` と同じ値にする（テストで突き合わせている）。
abstract final class DemoStaffAccount {
  static const email = 'demo-staff@example.com';
  static const password = 'demo-staff-password';
}
